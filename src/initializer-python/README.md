# 
构建一个python版本替代原来的逻辑

## 构建并推送新镜像（示例）
docker build -t higress-registry.cn-hangzhou.cr.aliyuncs.com/higress/initializer-python:latest src/initializer-python

- 若使用自定义 tag，设置 HIGRESS_INITIALIZER_PY_TAG 后再启动 compose。