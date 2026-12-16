# Install DSH and ACP on a remote machine

An SSH workspace can host a MoNexus Agent only when the remote account has an
agent runtime installed, a working model route, and the host is started with
`MONEXUS_AGENT_SSH=1`. The examples below use `me@10.0.0.10` and
`/home/me/.nvm/versions/node/v26.13.0`; replace them with your machine and
Node prefix. They install DSH (whose `acp` profile speaks ACP over stdio) and
the Claude ACP adapter, so either kind of Agent can run remotely.

## Automated setup

`scripts/remote_agent_setup.sh` performs the steps below over SSH and prints
the values for step 6. It assumes key-based SSH auth to the same account and
identity MoNexus uses, and it never reads the local credential store or prints
the key:

```bash
# Install/upgrade the pinned versions and point the acp profile at a custom
# OpenAI-compatible provider.
scripts/remote_agent_setup.sh --install --configure \
  --provider acme-gateway \
  --base-url https://gateway.example.com/v1 \
  --model acme-chat \
  --api-key-env ACME_API_KEY \
  --reasoning-effort max \
  me@10.0.0.10

# Store the route key from stdin. The default run above already verified both
# ACP handshakes; --no-probe skips that check.
printf '%s\n' "$ACME_API_KEY" | \
  scripts/remote_agent_setup.sh --store-key --api-key-env ACME_API_KEY \
  me@10.0.0.10
```

The script writes `~/.dsh/profiles/acp/cordis.patch.yml` with a timestamped
backup (a non-empty patch is replaced only with `--force`) and the `refs` entry
in `~/.dsh/.credentials.yaml` with mode 600. It does not create the MoNexus
machine, workspace, Agent or Chat, and it does not restart the host. Use
`--deepseek-compat` when the gateway needs the DeepSeek-style request switches.
Run `scripts/remote_agent_setup.sh --help` for every option and for the
`--port`, `--identity` and `--node-prefix` variants.

## 1. Check the remote runtime

Node.js 20 or newer and npm must be available to the remote account. A plain
`ssh host command` runs with a minimal PATH, so check through a login shell:

```bash
ssh -t me@10.0.0.10 'bash -lc "node -v && npm -v"'
```

The examples below assume npm global installs under the account's nvm prefix,
for example `~/.nvm/versions/node/v26.13.0`. If `node` is not on the login
PATH, install it first (nvm, distro package or a `~/.local/bin` symlink).

## 2. Install DSH and the ACP adapter

```bash
ssh me@10.0.0.10
export PATH="$HOME/.local/bin:$PATH"
npm install -g --no-audit --no-fund \
  --allow-scripts=@deepseek-ai/dsh-subprocess-local,koffi,node-pty,protobufjs \
  @deepseek-ai/dsh@0.2.2-rc.5 \
  @agentclientprotocol/claude-agent-acp@0.113.0
```

`--allow-scripts` is required by npm 11 and newer, which block lifecycle
scripts by default; the four named packages need their install hooks. Omit
the flag on older npm. Use the version pair above unless you are deliberately
testing another one.

## 3. Resolve the absolute paths

`ssh -T` starts the Agent through a fixed `sh -c` script with the remote
account's reduced PATH, so a bare `dsh` will normally not resolve. Record the
absolute node and JavaScript entry points to put into the MoNexus Agent:

```bash
NODE="$(readlink -f "$(command -v node)")"
DSH_JS="$(npm root -g)/@deepseek-ai/dsh/lib/bin.js"
ACP_JS="$(npm root -g)/@agentclientprotocol/claude-agent-acp/dist/index.js"
printf 'command: %s\nDSH args: %s --profile acp\nACP args: %s\n' \
  "$NODE" "$DSH_JS" "$ACP_JS"
```

For the example prefix the result is:

```
command: /home/me/.nvm/versions/node/v26.13.0/bin/node
DSH args: /home/me/.nvm/versions/node/v26.13.0/lib/node_modules/@deepseek-ai/dsh/lib/bin.js --profile acp
ACP args: /home/me/.nvm/versions/node/v26.13.0/lib/node_modules/@agentclientprotocol/claude-agent-acp/dist/index.js
```

If your remote account uses a different prefix, use the paths it prints — do
not copy the example verbatim.

## 4. Verify ACP initialize

```bash
printf '%s\n' \
  '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1}}' \
  | "$NODE" "$DSH_JS" --profile acp
```

The first stdout line must be an ACP response with
`"protocolVersion":1` and `agentInfo.name` `deepseek-harness-acp`. Repeat with
`"$NODE" "$ACP_JS"` for the Claude adapter; it reports
`agentInfo.name` `@agentclientprotocol/claude-agent-acp`. Diagnostics go to
stderr; ACP stdout must stay JSON-RPC only. Check the remote install with
`--version` too (`0.2.2-rc.5` and `0.113.0` in the example).

## 5. Configure model credentials on the remote account

MoNexus never copies model keys or private keys to the remote machine; the
remote account authenticates itself:

- DSH: configure a model route and its key for the `acp` profile. The shipped
  route is `deepseek-official`, which needs `DEEPSEEK_API_KEY` stored through
  DSH's credentials service (its web Models page writes it) or present in the
  launching environment. A plain `ssh -T` session does not read `.bashrc`, so
  exporting the key in an interactive shell is not enough; use the credentials
  service, or override `~/.dsh/profiles/acp/cordis.patch.yml` to a route whose
  key is already stored on the remote account. Without a key, `session/prompt`
  fails with `no API key for provider route "deepseek-official"` even though
  `initialize` and `session/new` succeed.
- Claude: run `claude` once on the remote account and complete login.

Do not copy `~/.ssh`, `~/.dsh/.credentials.yaml` or other secrets into the
MoNexus state directory. The host only stores the machine's SSH identity
reference and never logs credentials.

### Custom OpenAI-compatible provider

The shipped `deepseek-official` route is not the only option: the `acp` profile
already mounts `@deepseek-ai/dsh-llm-pi-ai`, so `cordis.patch.yml` can declare
any OpenAI-compatible endpoint. This patch registers an `acme-gateway` route,
selects it for both the default model and the ACP app, and keeps the key out of
the file by naming a credential reference:

```yaml
- id: agent-default-model
  name: '@deepseek-ai/dsh-agent-default-model'
  config:
    provider: acme-gateway
    model: acme-chat
- id: llm-pi-ai
  name: '@deepseek-ai/dsh-llm-pi-ai'
  config:
    providers:
      acme-gateway:
        apiKeyEnv: ACME_API_KEY
        api: openai-completions
        baseURL: https://gateway.example.com/v1
        models:
          - id: acme-chat
            name: acme-chat
- id: acp
  name: '@deepseek-ai/dsh-acp'
  config:
    provider: acme-gateway
    model: acme-chat
```

Store `ACME_API_KEY` through DSH's Models page or as a `refs` entry in
`~/.dsh/.credentials.yaml` (mode 600), exactly like the shipped route:

```yaml
version: 1
refs:
  ACME_API_KEY: <key>
```

`apiKeyEnv` is a credential reference resolved per request; omitting it keeps
the route keyless. A model can declare `reasoningEfforts` and the two profile
entries can set `reasoningEffort`; `compat` switches such as
`supportsDeveloperRole` and `maxTokensField` reshape requests for gateways that
need them. Changes take effect on the next request, so no DSH restart is
required. The setup script writes this patch with `--configure` and stores the
key with `--store-key`; see [Automated setup](#automated-setup).

## 6. Create a remote Agent with absolute command/args

Register the machine with example values:

```bash
monexus host machine add --name box --host 10.0.0.10 --port 22 --user me \
  --identity ~/.ssh/id_ed25519 --use-ssh-config false \
  --host-key-policy accept-new --known-hosts-file ~/.monexus/known_hosts
monexus host machine probe --id mch_... --timeout-seconds 10
```

In **Manage → Bots** → **Agents**, create an Agent with launch kind **ACP**
whose software is `dsh` (or Claude), and enter the absolute paths from step 3
(or the `command`/`args` values the setup script printed):

| Field | DSH | Claude |
| --- | --- | --- |
| command | `/home/me/.nvm/versions/node/v26.13.0/bin/node` | same node path |
| args | `/home/me/.nvm/versions/node/v26.13.0/lib/node_modules/@deepseek-ai/dsh/lib/bin.js --profile acp` | `/home/me/.nvm/versions/node/v26.13.0/lib/node_modules/@agentclientprotocol/claude-agent-acp/dist/index.js` |

Separate the arguments with spaces in the desktop form; these paths contain no
spaces. A bare `dsh` also fails when the remote PATH lacks its bin directory
(usually `~/.nvm/.../bin` or `~/.local/bin`); the absolute form is the reliable
choice for `ssh -T`. The runtime binding is fixed when an Agent is created, so
create a new Agent for the remote machine instead of reusing one that was
created with a bare command.

Then open a workspace on that machine in **Manage → Projects**, create a Chat
with the remote workspace and the Agent, and send a message. The first send
starts the session and queues the prompt.

## 7. Start the host with remote Agent execution enabled

Stop any host that is already running first: `monexus start` reuses a live
host and cannot change its environment (`monexus stop`, or stop the
`monexus-host serve` process directly).

```bash
monexus stop
MONEXUS_AGENT_SSH=1 monexus start
# or, managing the host directly:
MONEXUS_AGENT_SSH=1 monexus-host serve --state-dir ~/.monexus
```

The gate is off by default. Without it, `chat.agent_session.start` returns
`agent sessions currently run only on local workspaces`, and the Chat shows
that the remote runtime is not enabled; with it, the host launches the adapter
through `ssh -T`, using the machine's stored identity, known-hosts file and
host-key policy. Remote sessions keep the same failure semantics: losing the
transport ends `lost`/`interrupted`, never a silent success. The host does not
auto-install anything on the remote machine; repeat the steps above after
replacing the remote OS or Node prefix.
