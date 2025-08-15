docker run --rm --gpus all -p 8000:8000 \
  -v $PWD/data/models:/models \
  ghcr.io/ggml-org/llama.cpp:server-cuda \
  -m /models/gpt-oss-20b-mxfp4.gguf \
  --host 0.0.0.0 --port 8000 \
  --ctx-size 4096 --n-gpu-layers 100 --batch-size 64

