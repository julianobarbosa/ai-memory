# Runbook: Running `ai-memory` in Docker

Operational runbook for starting, verifying, and maintaining `ai-memory` in Docker. For deeper homelab/NAS walkthroughs, see [deploy.md](deploy.md) and [https-via-proxy.md](https-via-proxy.md).

## 1. Prerequisites

- Docker Engine + Docker Compose v2 (`docker compose`), or Podman.
- Published images (`docker.io/akitaonrails/ai-memory:latest`) support `linux/amd64` and `linux/arm64` natively.
- The container runs as UID/GID `1000:1000` (`ai-memory`) and stores state in `/data` (`db/memory.sqlite` + `wiki/`).

---

## 2. Startup Modes

### Option A: Quick Start (Prebuilt Image, Local Loopback)

Best for local workstation use. Runs in zero-LLM mode by default (FTS5 search and rule-based summaries work with no API keys).

**PowerShell (Windows / Docker Desktop):**

```powershell
docker run -d --name ai-memory `
    --restart unless-stopped `
    -p 127.0.0.1:49374:49374 `
    -v ai-memory-data:/data `
    docker.io/akitaonrails/ai-memory:latest
```

**Bash (Linux / macOS / WSL2):**

```bash
docker run -d --name ai-memory \
    --restart unless-stopped \
    -p 127.0.0.1:49374:49374 \
    -v ai-memory-data:/data \
    docker.io/akitaonrails/ai-memory:latest
```

*(Optional)* Enable LLM consolidation and hybrid vector retrieval by passing environment variables (e.g., `-e AI_MEMORY_LLM_PROVIDER=anthropic -e ANTHROPIC_API_KEY=sk-ant-... -e AI_MEMORY_EMBEDDING_PROVIDER=openai -e OPENAI_API_KEY=sk-...`).

### Option B: Local Build with Docker Compose

Uses [docker/docker-compose.yml](../docker/docker-compose.yml) to build `ai-memory:local` from [docker/Dockerfile](../docker/Dockerfile) and bind to `127.0.0.1:49374`.

1. *(Optional)* Create `docker/.env` for LLM/embedding keys (see [docker/.env.production.example](../docker/.env.production.example) for supported variables).
2. Start the container from the `docker/` directory:

   ```bash
   cd docker
   docker compose up -d
   ```

### Option C: Homelab / LAN Deployment (Authenticated)

For any non-loopback bind (`0.0.0.0:49374`), **always enable bearer-token auth** and set `AI_MEMORY_ALLOWED_HOSTS`.

1. Copy the templates in `docker/`:

   ```bash
   cp docker/docker-compose.prod.yml.example docker/docker-compose.prod.yml
   cp docker/.env.production.example docker/.env.production
   ```

2. Generate a bearer token and add it to `docker/.env.production` as `AI_MEMORY_AUTH_TOKEN`:

   ```bash
   docker run --rm docker.io/akitaonrails/ai-memory:latest generate-auth-token
   ```

3. Edit `docker/.env.production` to set `AI_MEMORY_AUTH_TOKEN`, `AI_MEMORY_ALLOWED_HOSTS` (e.g., `myhost.local,192.168.1.10,localhost,127.0.0.1`), and any optional LLM/embedding keys.
4. Prepare the host data directory with `1000:1000` ownership (matching `volumes:` in [docker/docker-compose.prod.yml.example](../docker/docker-compose.prod.yml.example)):

   ```bash
   sudo mkdir -p /var/opt/docker/utils/ai-memory/data
   sudo chown -R 1000:1000 /var/opt/docker/utils/ai-memory/data
   ```

5. Start the service:

   ```bash
   docker compose -f docker/docker-compose.prod.yml up -d
   ```

   *(For TLS termination, use [docker/compose.tls.caddy.yml](../docker/compose.tls.caddy.yml) or [docker/compose.tls.cloudflared.yml](../docker/compose.tls.cloudflared.yml); see [https-via-proxy.md](https-via-proxy.md).)*

---

## 3. Verify the Server

1. **Check container health** (runs `/usr/local/bin/ai-memory status` every 30s):

   ```bash
   docker inspect --format='{{.State.Health.Status}}' ai-memory
   # Expected: healthy
   ```

2. **Check status directly:**

   ```bash
   docker exec ai-memory /usr/local/bin/ai-memory status
   ```

3. **Check endpoints:**
   - **MCP endpoint:** `http://127.0.0.1:49374/mcp` (a `curl` GET returns a JSON-RPC error, confirming the server is responding)
   - **Web UI:** `http://127.0.0.1:49374/web` (enabled by default via `--enable-web` in the image `CMD`)

---

## 4. Wire Your Coding Agents

Once the container is healthy, register MCP and hooks for your agent CLI (for example `claude-code`, `codex`, `cursor`, `gemini-cli`, `opencode`):

```bash
ai-memory install-mcp --client claude-code --apply
ai-memory install-hooks --agent claude-code --apply
```

- On **Windows with Docker Desktop**, see [windows.md](windows.md) (Scenario B) for the Windows wrapper and `host.docker.internal` setup.
- On **Linux/macOS**, see [README.md](../README.md#docker) for installing the `ai-memory-wrapper` script.

---

## 5. Day-2 Operations

- **View logs:**

  ```bash
  docker logs -f ai-memory
  ```

- **Stop / Restart:**

  ```bash
  docker compose -f docker/docker-compose.yml down
  docker compose -f docker/docker-compose.yml up -d
  ```

- **Upgrade image:**

  ```bash
  docker compose -f docker/docker-compose.prod.yml pull
  docker compose -f docker/docker-compose.prod.yml up -d
  ```

- **Backups:** Run `ai-memory backup` for an online snapshot, or stop the container before copying `/data` or the `ai-memory-data` volume (never copy a live SQLite database file directly). See [backup.md](backup.md).
