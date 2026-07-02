# ollama
repository for ollama server using docker compose

## start up

```bash
make 
```

or `make up`


## terminate

```bash
make down
```


## remove container

```bash
make clean
```

## using gemma4

### on codex

```bash
make codex
```

`codex-home/config.toml` is tracked so the Codex container can point at the
local Ollama provider. Runtime Codex state, including `codex-home/skills`, is
left untracked and should be recreated by the Codex CLI inside the mounted
`CODEX_HOME`.

### on claude

```bash
make claude
```
