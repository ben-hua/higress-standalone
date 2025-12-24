<h1 align="center">
    <img src="https://img.alicdn.com/imgextra/i2/O1CN01NwxLDd20nxfGBjxmZ_!!6000000006895-2-tps-960-290.png" alt="Higress" width="240" height="72.5">
  <br>
  Higress （独立运行版）
</h1>

[Higress](https://github.com/alibaba/higress/) 是基于阿里内部两年多的 Envoy Gateway 实践沉淀，以开源 [Istio](https://github.com/istio/istio) 与 [Envoy](https://github.com/envoyproxy/envoy) 为核心构建的下一代云原生网关。

提到了云原生，大家就会想到 Kubernetes（K8s）。那么 Higress 能否脱离 K8s 独立部署呢？本项目就针对这一需求提出了一种相应的解决方案。

## 注意

Standalone 模式没有大规模生产使用过，目前主要用于本地部署测试的场景，如果生产部署更建议云原生模式部署：https://higress.io/zh-cn/docs/ops/deploy-by-helm

如果是部署在阿里云上，也可以考虑使用 [Higress 企业版](https://higress.cn/cloud/)，这是完全托管的模式，也可以视作是独立部署，不依赖 K8s。

## 前置需求

为了拉平不同操作系统的运行时差异，当前版本的部署方案是基于 Docker Compose 设计的。所以在使用这一方案进行部署之前，请先在本机安装好 Docker Compose，随后确认以下命令可以正常运行并输出 Docker Compose CLI 的帮助信息：

```bash
docker compose
```

## 快速开始

下载本项目的代码后，在命令行中执行以下命令：

```bash
./bin/configure.sh -a
```

依照命令行提示输入所需要的配置参数。脚本会自动写入配置并启动 Higress。

在浏览器中打开 [http://localhost:8080/](http://localhost:8080/) ，并使用 admin 作为用户名和密码进行登录，即可正常通过 Higress Console 操作 Higress 的路由配置。所有配置的域名均需要先通过 hosts 文件将其强制解析至 127.0.0.1 再进行访问。

有关 Higress 自身的详细使用方法，请查看 [Higress 官网](http://higress.io/)。

## 使用方法

在 bin 目录中存放有 Higress 独立运行版所需的各种操作脚本。本节将介绍各个脚本的具体功能和使用方法。

### configure.sh

初始化 Higress 的配置，包括依赖的 Nacos 配置服务、各个组件的启动配置、Console 的初始管理员密码等等。

参数列表：
  * -a, --auto-start

  配置完成后自动启动。

  * -c, --config-url=URL

    配置服务的 URL。
    - 若使用独立部署的 Nacos 服务，URL 格式为：nacos://192.168.0.1:8848
    - 若在本地磁盘上保存配置，URL 格式为：file:///opt/higress/conf

  * --use-builtin-nacos

    使用内置的 Nacos 服务。不建议用于生产环境。如果设置本参数，则无需设置 `-c` 参数

  * --nacos-ns=NACOS-NAMESPACE

    用于保存 Higress 配置的 Nacos 命名空间 ID。默认值为 `higress-system`。

  * --nacos-username=NACOS-USERNAME

    用于访问 Nacos 的用户名。仅用于 Nacos 启动了认证的情况下。

  * --nacos-password=NACOS-PASSWORD

    用于访问 Nacos 的用户密码。仅用于 Nacos 启动了认证的情况下。

  * --nacos-access-key=NACOS-ACCESS-KEY

    用于访问 Nacos 的 Access Key（AKSK 认证方式）。仅用于 Nacos 启动了 AKSK 认证的情况下。

  * --nacos-secret-key=NACOS-SECRET-KEY

    用于访问 Nacos 的 Secret Key（AKSK 认证方式）。仅用于 Nacos 启动了 AKSK 认证的情况下。

  * -k, --data-enc-key=KEY

    用于加密敏感配置数据的密钥。长度必须为 32 个字符。若未设置，Higress 将自动生成一个随机的密钥。若需集群部署，此项必须设置。

  * --nacos-service-port=NACOS-SERVICE-PORT

    内置 Nacos API 在服务器本地监听的端口。默认值为 8848。

  * --nacos-console-port=NACOS-CONSOLE-PORT

    内置 Nacos Console 在服务器本地监听的端口。默认值为 8888。

  * --gateway-http-port=GATEAWY-HTTP-PORT

    Higress Gateway 在服务器本地监听的 HTTP 端口。默认值为 80。

  * --gateway-https-port=GATEWAY-HTTPS-PORT

    Higress Gateway 在服务器本地监听的 HTTPS 端口。默认值为 443。

  * --gateway-metrics-port=GATEWAY-METRIC-PORT

    Higress Gateway 在服务器本地监听的用于暴露运行指标端口。默认值为 15020。

  * --console-port=CONSOLE-PORT

    Higress Console 在服务器本地监听的端口。默认值为 8080。

  * -r, --rerun

    在 Higress 已配置完成后重新执行配置流程。

  * -h, --help

    显示帮助信息。

### reset.sh

重置 Higress 配置至原始状态。已启动的 Higress 服务也将被中止。

### startup.sh

启动 Higress 服务。

### shutdown.sh

关闭运行中的 Higress 服务。

### status.sh

查看 Higress 各组件的运行状态。

输出示例：

```bash
$ ./bin/status.sh
NAME                   COMMAND                  SERVICE             STATUS              PORTS
higress-apiserver-1    "/apiserver --secure…"   apiserver           running (healthy)
higress-console-1      "/app/start.sh"          console             running             0.0.0.0:8080->8080/tcp, :::8080->8080/tcp
higress-controller-1   "/usr/local/bin/higr…"   controller          running (healthy)
higress-gateway-1      "/usr/local/bin/pilo…"   gateway             running (healthy)   0.0.0.0:80->80/tcp, :::80->80/tcp, 0.0.0.0:443->443/tcp, :::443->443/tcp
higress-nacos-1        "bin/docker-startup.…"   nacos               running (healthy)   0.0.0.0:8848->8848/tcp, :::8848->8848/tcp, 0.0.0.0:9848->9848/tcp, :::9848->9848/tcp
higress-pilot-1        "/usr/local/bin/higr…"   pilot               running (healthy)
higress-precheck-1     "/bin/bash ./prechec…"   precheck            exited (0)
```

### logs.sh

查看 Higress 各组件的运行日志。

## 设计文档

- [方案整体设计](./docs/design.md)
- [Nacos 配置模型设计](./docs/nacos.md)

## 部署到 vm

```bash
chmod +x bin/deploy-gateway.sh
./bin/deploy-gateway.sh \
  --gateways "gw1.example.com gw2.example.com gw3.example.com" \
  --remote-path "/opt/higress" \
  --ssh-user "ubuntu" \
  --pilot-ip "10.0.0.11" \
  --apiserver-ip "10.0.0.11" \
  --ssh-key "/path/to/key"
```

检查清单（修正后的完整流程）

✅ 先决条件

- 在 control-plane 主机 A 上运行：./bin/configure.sh --config-url=nacos://172.30.96.129:8080 --nacos-username=nacos --nacos-password=nacos （或加 -r 重新配置）
- 验证 .env 现在是 CONFIG_STORAGE='nacos'，NACOS_SERVER_URL='http://172.30.96.129:8080/nacos'

✅ 部署控制面（在 control-plane 主机 A/B）

- 在 control-plane-A 上运行 docker-compose up -d apiserver controller pilot console prometheus loki grafana
- 在 control-plane-B 上运行 docker-compose up -d controller pilot （或相同配置）
- 验证服务健康：curl -k https://localhost:8443/readyz 应返回 OK

✅ 初始化配置（在 control-plane 主机 A）

- 运行 docker-compose run --rm prepare
- 验证 volumes/pilot/cacerts 和 volumes/pilot/config 已生成

✅ 部署数据面（使用改进的 deploy-gateway.sh）

- 确定 control-plane 的内网 IP（例如 10.0.0.11）
- 运行改进的部署脚本：

  ```bash
  ./bin/deploy-gateway.sh \
  --gateways "gw1 gw2 gw3" \
  --remote-path "/opt/higress" \
  --ssh-user "root" \
  --pilot-ip "10.0.0.11" \
  --apiserver-ip "10.0.0.11"
  ```

- 在每个 gateway 主机验证：curl -k http://127.0.0.1:15021/healthz/ready




### 建议的“生产高可用”完整流程（可直接替换 README 这段）
你可以把下面这段作为修正版，替换你现在的 149–194 逻辑说明（按实际 IP / LB 地址替换）：

#### ✅ 先决条件

- 准备外部 Nacos 集群（自身已高可用），访问地址例如：nacos://172.30.96.129:8848。
- 在 control-plane 主机 A 上执行一次配置：

  ```bash
      cd /opt/higress   # 按你的实际安装路径
    ./bin/configure.sh \
      --config-url=nacos://172.30.96.129:8848 \
      --nacos-username=nacos \
      --nacos-password=nacos
  ```

- 确认 compose/.env：
  - CONFIG_STORAGE='nacos'
  - NACOS_SERVER_URL='http://172.30.96.129:8848/nacos'（端口按你实际 Nacos 端口）

> 注意：不使用 -a，避免在 control-plane 主机上自动拉起 gateway。

#### ✅ 部署控制面（高可用）

- **在 control-plane 主机 A：**
  ```bash
    cd /opt/higress/compose
    docker-compose up -d apiserver controller pilot console prometheus loki grafana
  ```
- **在 control-plane 主机 B：**
  - 拷贝配置和证书目录（下面假设 A IP 为 10.0.0.11，B 为 10.0.0.12）：
    ```bash
          # 在 B 上执行
      scp -r root@10.0.0.11:/opt/higress/compose/.env /opt/higress/compose/
      scp -r root@10.0.0.11:/opt/higress/volumes/pilot /opt/higress/volumes/
      ```
  - 启动控制面组件（至少 controller / pilot，如果需要也可启动第二个 apiserver 和 console）：
    ```bash
           cd /opt/higress/compose
     docker-compose up -d controller pilot
     # 如需 apiserver/console 冗余：
     # docker-compose up -d apiserver console
    ```
- **在有 apiserver 的控制面节点上检查：**
  ```bash
  curl -k https://127.0.0.1:8443/readyz
  # 期望返回 OK
  ```

- **为控制面配置负载均衡（强烈建议）**

  - 在 control-plane A / B 前面创建一个 内网负载均衡或 VIP，例如：
    - VIP：10.0.0.100
    - 后端：10.0.0.11、10.0.0.12
  - LB 上转发（示例）：
    - 10.0.0.100:8443 → 两台 apiserver
    - 10.0.0.100:15010/15012 → 两台 pilot（按实际端口）
    - 10.0.0.100:8080 → 两台 console（如有）

#### ✅ 初始化配置（只在 control-plane 主机 A 做一次）

  ```
      cd /opt/higress/compose
      docker-compose run --rm prepare
  ```

- 验证：
  - volumes/pilot/cacerts 已生成
  - volumes/pilot/config 已生成

- 如前未同步给 B，则现在再同步一次这两个目录到 B。

#### ✅ 部署数据面（多 ECS，多 gateway）

- 确定 控制面的 LB / VIP 内网地址，例如：10.0.0.100。
- 在安装目录（含 bin/deploy-gateway.sh）执行：
  ```bash
      ./bin/deploy-gateway.sh \
    --gateways "gw1 gw2 gw3" \
    --remote-path "/opt/higress" \
    --ssh-user "root" \
    --pilot-ip "10.0.0.100" \
    --apiserver-ip "10.0.0.100"
  ```
- 在每台 gateway 主机上验证：
  ```bash
      curl -k http://127.0.0.1:15021/healthz/ready
  ```

### 小结
- **你的原流程方向正确：** 外部 Nacos、多 ECS gateway、双 control-plane 节点都没问题。
- 为了真正高可用，需要补上三点：
  - control-plane 上取消 configure.sh -a，用手动 docker-compose up 精确控制。
  - prepare 生成的证书/配置目录要同步到所有跑 pilot 的 control-plane 节点。
  - gateway 访问 control-plane 时用 LB / VIP 地址 而不是单机 IP（或者改 compose 支持多 IP）。