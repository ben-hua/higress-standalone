#!/usr/bin/env bash
set -euo pipefail

PLUGINS_URL="${PLUGINS_URL:-https://github.com/higress-group/higress-console/blob/main/backend/sdk/src/main/resources/plugins/plugins.properties?spm=36971b57.1af506ae.0.0.7ded213dIOXgWl&file=plugins.properties}"
OUT_DIR="${OUT_DIR:-plugins}"
ORAS_BIN="${ORAS_BIN:-oras}"

need() { command -v "$1" >/dev/null 2>&1 || { echo "缺少依赖：$1" >&2; exit 1; }; }
need curl
need "$ORAS_BIN"
need jq
need tar
need sed
need grep
need mktemp
need find

mkdir -p "$OUT_DIR"

to_raw_github_url() {
  local url="$1"
  url="${url%%\?*}"
  url="${url/https:\/\/github.com\//https:\/\/raw.githubusercontent.com\/}"
  url="${url/\/blob\//\/}"
  echo "$url"
}

RAW_URL="$(to_raw_github_url "$PLUGINS_URL")"

echo "读取插件清单：$PLUGINS_URL"
echo "Raw URL：$RAW_URL"
echo "输出目录：$OUT_DIR"
echo

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

PROP_FILE="$WORK_DIR/plugins.properties"
curl -fsSL "$RAW_URL" -o "$PROP_FILE"

mapfile -t ITEMS < <(
  sed -E 's/[[:space:]]+#.*$//' "$PROP_FILE" \
  | sed -E 's/^[[:space:]]+|[[:space:]]+$//g' \
  | sed '/^\s*$/d' \
  | grep -vE '^\s*#' \
  | grep -E '^[A-Za-z0-9_.-]+=oci://'
)

echo "发现 ${#ITEMS[@]} 个插件条目"
echo

fail=0
ok=0

for raw in "${ITEMS[@]}"; do
  line="$(echo "$raw" | sed 's/[[:space:]]//g')"
  name="${line%%=*}"
  ref="${line#*=}"
  ref="${ref#oci://}"

  if [[ "$ref" != *":"* ]]; then
    echo "[FAIL] 缺少 tag（版本号）：$ref"
    fail=$((fail+1))
    continue
  fi
  repo="${ref%%:*}"
  ver="${ref##*:}"
  out="$OUT_DIR/${name}-${ver}.wasm"

  # ====== 已存在则跳过 ======
  if [[ -f "$out" ]]; then
    echo "========== [$name] =========="
    echo "OUT: $out"
    echo "[SKIP] 已存在，跳过下载"
    echo
    ok=$((ok+1))
    continue
  fi

echo "========== [$name] =========="
echo "REF: $ref"
echo "OUT: $out"

  manifest="$WORK_DIR/${name}-${ver}.manifest.json"
  if ! "$ORAS_BIN" manifest fetch "$ref" > "$manifest"; then
    echo "[FAIL] manifest fetch 失败：$ref"
    fail=$((fail+1))
    echo
    continue
  fi

  layer_count="$(jq '.layers | length' "$manifest")"
  if [[ "$layer_count" -eq 0 ]]; then
    echo "[WARN] manifest 没有 layers（可能是 referrers/附件工件形式），跳过：$ref"
    fail=$((fail+1))
    echo
    continue
  fi

  found=0

  for i in $(seq 0 $((layer_count-1))); do
    dg="$(jq -r ".layers[$i].digest" "$manifest")"
    mt="$(jq -r ".layers[$i].mediaType" "$manifest")"

    echo "-> layer#$((i+1)) $mt $dg"

    layer_blob="$WORK_DIR/${name}-${ver}.layer$((i+1)).blob"
    if ! "$ORAS_BIN" blob fetch "${repo}@${dg}" --output "$layer_blob"; then
      echo "[FAIL] blob fetch 失败：${repo}@${dg}"
      fail=$((fail+1))
      continue
    fi

    # ====== 新增：直接 wasm layer ======
    # 常见：application/vnd.module.wasm.content.layer.v1+wasm
    if [[ "$mt" == *"+wasm"* || "$mt" == *"/wasm"* || "$mt" == *"wasm" ]]; then
      # 如果这层就是 wasm，就直接输出
      mv -f "$layer_blob" "$out"
      echo "   ✅ 直接 wasm layer 输出完成：$out"
      found=1
      break
    fi

    # ====== 传统：tar.gz 里找 wasm ======
    extract_dir="$WORK_DIR/${name}-${ver}.layer$((i+1)).extract"
    mkdir -p "$extract_dir"

    if tar -tzf "$layer_blob" >/dev/null 2>&1; then
      tar -xzf "$layer_blob" -C "$extract_dir"
      mapfile -t wasm_files < <(
        find "$extract_dir" -type f \( -name "*.wasm" -o -name "*.wasm.gz" -o -name "*.wasm.br" \) 2>/dev/null || true
      )

      if [[ "${#wasm_files[@]}" -gt 0 ]]; then
        wf="${wasm_files[0]}"
        tmp_out="$WORK_DIR/${name}-${ver}.tmp.wasm"
        echo "   找到：$wf"

        case "$wf" in
          *.wasm)
            cp -f "$wf" "$tmp_out"
            ;;
          *.wasm.gz)
            need gzip
            gzip -dc "$wf" > "$tmp_out"
            ;;
          *.wasm.br)
            need brotli
            brotli -d -c "$wf" > "$tmp_out"
            ;;
        esac

        mv -f "$tmp_out" "$out"
        echo "   ✅ 输出完成：$out"
        found=1
        break
      else
        echo "   tar.gz 内未发现 wasm"
      fi
    else
      echo "   非 tar.gz 且非 wasm layer，跳过"
    fi
  done

  if [[ "$found" -eq 1 ]]; then
    ok=$((ok+1))
  else
    echo "[FAIL] 未能提取 wasm：$ref"
    fail=$((fail+1))
  fi

  echo
done

echo "完成：成功 $ok 个，失败 $fail 个。"
if [[ "$fail" -gt 0 ]]; then
  exit 1
fi
