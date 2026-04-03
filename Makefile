# ==========
# tasks
default: all

all: up

reup: down up


# ==========
# interaction tasks
bash:
	docker compose exec ollama /bin/bash

gpt-oss:
	docker compose exec ollama ollama run gpt-oss:20b

gpt-oss-custom:
	docker compose exec ollama ollama run gpt-oss-custom


codex:
	@docker compose exec codex codex

claude:
	@docker compose exec claude claude

# ==========
# docker compose aliases
up:
	docker compose up -d

active:
	docker compose up

ps images down build:
	docker compose $@

im: images

build-no-cache:
	docker compose build --no-cache

clean: clean-containers

clean-containers:
	docker compose down --rmi all

clean-cert:
	rm -rf .certs

clean-codex:
	ls -d codex-home/* | grep -Ev '.toml|skills' | xargs -r rm -rf

