#!/usr/bin/sh
d=$(cd $(dirname $0) && pwd)
cd $d/../


# url=https://huggingface.co/unsloth/gpt-oss-20b-GGUF/resolve/main/gpt-oss-20b-Q8_0.gguf?download=true
url=https://huggingface.co/unsloth/gpt-oss-20b-GGUF/resolve/main/gpt-oss-20b-Q4_K_M.gguf?download=true
gguf=$(basename $url | perl -pe 's/\?.*$//')

wget $url -O $gguf

