# setup-ai-logging-complete

Shell script to bootstrap a complete AI API logging and vectorisation setup for:

- OpenAI Codex (e.g. `code-davinci`, `code-cushman`)
- GitHub Copilot (Codex under the hood, Copilot-specific formats)
- Anthropic Claude

The goal is to **catch, log, and vectorise the API calls** made from editors and tools (e.g. VS Code extensions) so that prompts and responses can be searched and reused later – even when individual projects never got proper logging wired in.

This is intended for personal developer workflows where you are wrapping Claude, Copilot, or Codex in tools and want a durable library of interactions.

---

## What the script sets up

Running `setup_ai_logging_complete.sh` will:

1. **Create a log workspace**

   ```text
   ~/Documents/ai-logs/
   ├── codex/        # OpenAI Codex-specific logs (if configured)
   ├── copilot/      # GitHub Copilot logs (if configured)
   ├── claude/       # Claude/Anthropic logs (if configured)
   ├── api-logs/     # Raw intercepted HTTP requests/responses (mitmproxy)
   ├── vectors/      # Stored embeddings
   └── scripts/      # Python processors and helper scripts
   ```

2. **Install dependencies** (via `pip3 --user`)

   - `watchdog`
   - `sqlite3` (Python package)
   - `numpy`
   - `sentence-transformers`
   - `torch`
   - `pandas`
   - `jsonlines`
   - `mitmproxy`

3. **Create the main Python processor**

   `~/Documents/ai-logs/scripts/ai_log_processor_complete.py`:

   - Detects Codex, Copilot, and Claude formats
   - Parses prompts and completions from logs and intercepted traffic
   - Stores interactions in `ai_interactions.db` (SQLite)
   - Generates embeddings using `sentence-transformers` (`all-MiniLM-L6-v2`)
   - Stores embeddings in a `vectors` table for later semantic search

4. **Create a mitmproxy interceptor**

   `~/Documents/ai-logs/scripts/proxy_interceptor.py`:

   - Runs as a mitmproxy addon
   - Intercepts HTTP traffic to:
     - `api.openai.com`
     - `copilot-proxy.githubusercontent.com`
     - `api.anthropic.com`
     - `api.github.com`
   - Logs:
     - Request method, URL, headers, and body
     - Response status, headers, and body
   - Writes entries as JSONL into `~/Documents/ai-logs/api-logs/…`

5. **Update VS Code settings (if found)**

   The script looks for VS Code `settings.json` in typical locations and:

   - Enables verbose logging for Claude and Copilot
   - Points their log output into `~/Documents/ai-logs/…`
   - Configures VS Code to use the local proxy (`http://localhost:8080`) so mitmproxy can intercept calls
   - Sets `"extensions.logLevel": "trace"`

6. **Add shell aliases**

   Appends to `~/.zshrc`:

   ```bash
   alias ai-process='python3 ~/Documents/ai-logs/scripts/ai_log_processor_complete.py'
   alias ai-proxy='~/Documents/ai-logs/scripts/start_proxy.sh'
   alias ai-stats='sqlite3 ~/Documents/ai-logs/ai_interactions.db "SELECT service, api_type, COUNT(*) FROM interactions GROUP BY service, api_type;"'
   ```

---

## Requirements

- macOS or Linux (script assumes a Unix-like environment)
- `bash`
- `python3` and `pip3`
- `mitmproxy` installed and runnable in your `$PATH`
- Visual Studio Code (optional but assumed for extension logging)
- `zsh` if you want the aliases to land in `~/.zshrc`

> ⚠️ **Security note**
> This setup deliberately captures full HTTP request and response bodies, including headers. If you use API keys, auth tokens, or send sensitive content to AI APIs, those may end up in your local logs. Treat `~/Documents/ai-logs` as sensitive and never commit those logs to version control.

---

## Installation

1. **Clone the repository**

   ```bash
   git clone git@github.com:<your-username>/setup-ai-logging-complete.git
   cd setup-ai-logging-complete
   ```

2. **Make the script executable**

   ```bash
   chmod +x setup_ai_logging_complete.sh
   ```

3. **Run the script**

   ```bash
   ./setup_ai_logging_complete.sh
   ```

   The script will:

   - Create `~/Documents/ai-logs`
   - Install Python dependencies
   - Generate the Python processor and proxy scripts
   - Update VS Code settings (if found)
   - Add aliases to `~/.zshrc`
   - Run an initial processing pass over any existing logs

4. **Restart your shell**

   ```bash
   exec zsh
   ```

   or just open a new terminal window.

---

## Usage

### 1. Start the interceptor proxy

In a terminal:

```bash
ai-proxy
```

This runs mitmproxy via `start_proxy.sh` on port `8080` and begins logging API calls.

### 2. Use your tools as normal

- Use VS Code with Copilot / Claude
- Make API calls to OpenAI / Anthropic / GitHub from tools that honour your VS Code proxy settings

Requests and responses will be captured in `~/Documents/ai-logs/api-logs/…`.

### 3. Process and vectorise logs

In another terminal:

```bash
ai-process
```

This will:

- Parse Codex/Copilot/Claude interactions
- Insert them into `ai_interactions.db`
- Generate embeddings and store them in the `vectors` table

You can inspect stats with:

```bash
ai-stats
```

---

## Data model (high level)

Two main tables in `ai_interactions.db`:

- `interactions`

  - `timestamp`
  - `service` (`codex`, `copilot`, `claude`)
  - `api_type` (`openai`, `github`, `anthropic`)
  - `model`
  - `prompt`
  - `completion`
  - `temperature`, `max_tokens`, `tokens_used`
  - `hash` (unique content hash to deduplicate)
  - `raw_request`, `raw_response` (optional fields for future use)

- `vectors`
  - `interaction_id` (FK → `interactions`)
  - `vector` (raw bytes)
  - `dimension`
  - `created_at`

This gives you a simple foundation for semantic search over your personal AI interaction history.

---

## Security and privacy

- Do not commit logs or databases – `.gitignore` is configured to ignore common log/DB extensions and `ai-logs/`, but always check `git status` before committing.
- Assume logs contain secrets – API keys, auth headers, and sensitive prompts/responses can appear. Treat `~/Documents/ai-logs` like you would treat a password manager export.
- If you want to share this project or demo it, do so with synthetic logs and a separate test database.

---

## Development

Suggestions for extension:

- Add a small CLI to query by:
  - service and model
  - time ranges
  - semantic similarity to a query string
- Add optional redaction of obvious secrets (e.g. `Authorization` headers) before storing raw requests/responses.
- Support additional providers by adding new parsers and detection rules.

---

## Licence

Add your preferred licence here (e.g. MIT).
