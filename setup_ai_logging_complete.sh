cat << 'SETUP_SCRIPT' > ~/setup_ai_logging_complete.sh
#!/bin/bash

# Complete AI Logging Setup with Codex, Copilot, and Claude Support
set -e

echo "🚀 Setting up AI API logging for Codex, Copilot, and Claude..."

# Define base directory
AI_LOG_DIR="$HOME/Documents/ai-logs"

# Create directory structure
echo "📁 Creating directories..."
mkdir -p "$AI_LOG_DIR"/{copilot,codex,claude,api-logs,vectors,scripts}

# Install dependencies
echo "📦 Installing dependencies..."
pip3 install --user watchdog sqlite3 numpy sentence-transformers torch pandas jsonlines mitmproxy

# Create the complete processor with all formats
cat << 'PYTHON_SCRIPT' > "$AI_LOG_DIR/scripts/ai_log_processor_complete.py"
#!/usr/bin/env python3
"""
Complete AI Log Processor with Codex, Copilot, and Claude Support
"""

import json
import sqlite3
import hashlib
import re
from pathlib import Path
from datetime import datetime
import numpy as np
from sentence_transformers import SentenceTransformer
import torch
import os
import sys

class AILogProcessorComplete:
    def __init__(self, log_dir=None):
        self.log_dir = Path(log_dir or os.environ.get('HOME') + '/Documents/ai-logs')
        self.db_path = self.log_dir / "ai_interactions.db"
        self.vector_dir = self.log_dir / "vectors"
        self.vector_dir.mkdir(exist_ok=True)

        print("Loading embedding model...")
        self.model = SentenceTransformer('all-MiniLM-L6-v2')

        self.init_db()

        # API format patterns
        self.patterns = {
            'codex': {
                'request': r'"model":\s*"(code-davinci-\d+|code-cushman-\d+|codex[^"]*)"',
                'prompt': r'"prompt":\s*"([^"]*(?:\\.[^"]*)*)"',
                'completion': r'"text":\s*"([^"]*(?:\\.[^"]*)*)"'
            },
            'copilot': {
                'request': r'"model":\s*"(copilot[^"]*|cushman-[^"]*)"',
                'prompt': r'"prompt":\s*"([^"]*(?:\\.[^"]*)*)"',
                'messages': r'"messages":\s*\[(.*?)\]',
                'completion': r'"content":\s*"([^"]*(?:\\.[^"]*)*)"'
            },
            'claude': {
                'request': r'"model":\s*"(claude[^"]*)"',
                'messages': r'"messages":\s*\[(.*?)\]',
                'prompt': r'"content":\s*"([^"]*(?:\\.[^"]*)*)".*?"role":\s*"user"',
                'completion': r'"content":\s*"([^"]*(?:\\.[^"]*)*)".*?"role":\s*"assistant"'
            }
        }

    def init_db(self):
        """Initialize database with support for all services"""
        conn = sqlite3.connect(self.db_path)
        cursor = conn.cursor()

        cursor.execute('''
            CREATE TABLE IF NOT EXISTS interactions (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                timestamp TEXT,
                service TEXT,
                api_type TEXT,
                model TEXT,
                prompt TEXT,
                completion TEXT,
                temperature REAL,
                max_tokens INTEGER,
                tokens_used INTEGER,
                hash TEXT UNIQUE,
                raw_request TEXT,
                raw_response TEXT,
                vector_id INTEGER,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
            )
        ''')

        cursor.execute('''
            CREATE TABLE IF NOT EXISTS vectors (
                id INTEGER PRIMARY KEY AUTOINCREMENT,
                interaction_id INTEGER,
                vector BLOB,
                dimension INTEGER,
                created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
                FOREIGN KEY (interaction_id) REFERENCES interactions(id)
            )
        ''')

        # Indices for performance
        cursor.execute('CREATE INDEX IF NOT EXISTS idx_service ON interactions(service)')
        cursor.execute('CREATE INDEX IF NOT EXISTS idx_api_type ON interactions(api_type)')
        cursor.execute('CREATE INDEX IF NOT EXISTS idx_model ON interactions(model)')

        conn.commit()
        conn.close()

    def detect_format(self, content):
        """Detect which AI service format this is"""
        content_lower = content.lower()

        # OpenAI Codex detection
        if any(marker in content for marker in [
            'code-davinci', 'code-cushman', 'text-davinci-edit',
            'openai.com/v1/completions', 'openai.com/v1/engines'
        ]):
            return 'codex'

        # GitHub Copilot detection
        elif any(marker in content for marker in [
            'copilot', 'github.com', 'githubcopilot',
            'vscode-copilot', 'copilot-proxy'
        ]):
            return 'copilot'

        # Claude detection
        elif any(marker in content for marker in [
            'claude', 'anthropic', 'claude-3', 'claude-2',
            'anthropic.com', 'messages'
        ]):
            return 'claude'

        # Try to detect by API structure
        if '"prompt"' in content and '"choices"' in content:
            return 'codex'
        elif '"messages"' in content and '"role"' in content:
            if 'anthropic' in content_lower:
                return 'claude'
            else:
                return 'copilot'

        return None

    def parse_codex_format(self, content):
        """Parse OpenAI Codex API format"""
        entries = []

        # Codex request format
        # {
        #   "model": "code-davinci-002",
        #   "prompt": "def fibonacci(n):",
        #   "temperature": 0,
        #   "max_tokens": 100,
        #   "top_p": 1,
        #   "frequency_penalty": 0,
        #   "presence_penalty": 0,
        #   "stop": ["\n\n"]
        # }

        # Codex response format
        # {
        #   "id": "cmpl-xxx",
        #   "object": "text_completion",
        #   "created": 1234567890,
        #   "model": "code-davinci-002",
        #   "choices": [{
        #     "text": "\n    if n <= 1:\n        return n\n    return fibonacci(n-1) + fibonacci(n-2)",
        #     "index": 0,
        #     "logprobs": null,
        #     "finish_reason": "stop"
        #   }],
        #   "usage": {
        #     "prompt_tokens": 5,
        #     "completion_tokens": 35,
        #     "total_tokens": 40
        #   }
        # }

        try:
            # Try parsing as complete JSON
            data = json.loads(content)

            if 'prompt' in data and 'choices' in data:
                # This is a complete request+response
                entry = {
                    'service': 'codex',
                    'api_type': 'openai',
                    'timestamp': datetime.now().isoformat(),
                    'model': data.get('model', 'code-davinci-002'),
                    'prompt': data.get('prompt', ''),
                    'completion': data['choices'][0].get('text', '') if data.get('choices') else '',
                    'temperature': data.get('temperature', 0),
                    'max_tokens': data.get('max_tokens', 100),
                    'tokens_used': data.get('usage', {}).get('total_tokens', 0)
                }
                entries.append(entry)

        except json.JSONDecodeError:
            # Parse line by line for streaming logs
            lines = content.split('\n')
            current_entry = {}

            for line in lines:
                if 'prompt' in line:
                    match = re.search(r'"prompt":\s*"([^"]*(?:\\.[^"]*)*)"', line)
                    if match:
                        current_entry['prompt'] = match.group(1)

                if 'text' in line and 'choices' in line:
                    match = re.search(r'"text":\s*"([^"]*(?:\\.[^"]*)*)"', line)
                    if match:
                        current_entry['completion'] = match.group(1)

                if 'model' in line:
                    match = re.search(r'"model":\s*"([^"]*)"', line)
                    if match:
                        current_entry['model'] = match.group(1)

                # If we have both prompt and completion, save entry
                if current_entry.get('prompt') and current_entry.get('completion'):
                    entry = {
                        'service': 'codex',
                        'api_type': 'openai',
                        'timestamp': datetime.now().isoformat(),
                        **current_entry
                    }
                    entries.append(entry)
                    current_entry = {}

        return entries

    def parse_copilot_format(self, content):
        """Parse GitHub Copilot format"""
        entries = []

        # Copilot uses a similar format to Codex but with some variations
        # May include additional telemetry and context

        try:
            data = json.loads(content)

            # Check for Copilot-specific structure
            if 'prompt' in data or 'messages' in data:
                entry = {
                    'service': 'copilot',
                    'api_type': 'github',
                    'timestamp': datetime.now().isoformat(),
                    'model': data.get('model', 'copilot-codex')
                }

                # Handle prompt
                if 'prompt' in data:
                    entry['prompt'] = data['prompt']
                elif 'messages' in data:
                    for msg in data['messages']:
                        if msg.get('role') == 'user':
                            entry['prompt'] = msg.get('content', '')

                # Handle completion
                if 'choices' in data:
                    entry['completion'] = data['choices'][0].get('text', '')
                elif 'completions' in data:
                    entry['completion'] = data['completions'][0].get('text', '')

                if entry.get('prompt') or entry.get('completion'):
                    entries.append(entry)

        except json.JSONDecodeError:
            # Parse fragments
            if '"prompt"' in content:
                prompt_match = re.search(r'"prompt":\s*"([^"]*(?:\\.[^"]*)*)"', content)
                completion_match = re.search(r'"text":\s*"([^"]*(?:\\.[^"]*)*)"', content)

                if prompt_match or completion_match:
                    entry = {
                        'service': 'copilot',
                        'api_type': 'github',
                        'timestamp': datetime.now().isoformat(),
                        'prompt': prompt_match.group(1) if prompt_match else '',
                        'completion': completion_match.group(1) if completion_match else ''
                    }
                    entries.append(entry)

        return entries

    def parse_claude_format(self, content):
        """Parse Claude/Anthropic format"""
        entries = []

        try:
            data = json.loads(content)

            if 'messages' in data or 'prompt' in data:
                entry = {
                    'service': 'claude',
                    'api_type': 'anthropic',
                    'timestamp': datetime.now().isoformat(),
                    'model': data.get('model', 'claude-3')
                }

                # Parse messages format
                if 'messages' in data:
                    for msg in data['messages']:
                        if msg.get('role') == 'user':
                            entry['prompt'] = msg.get('content', '')
                        elif msg.get('role') == 'assistant':
                            entry['completion'] = msg.get('content', '')
                else:
                    entry['prompt'] = data.get('prompt', '')
                    entry['completion'] = data.get('completion', '')

                if entry.get('prompt') or entry.get('completion'):
                    entries.append(entry)

        except json.JSONDecodeError:
            # Handle non-JSON logs
            pass

        return entries

    def parse_log_content(self, content, source_file=None):
        """Parse any log content and detect format automatically"""
        entries = []

        # Detect format
        format_type = self.detect_format(content)

        if format_type == 'codex':
            entries = self.parse_codex_format(content)
        elif format_type == 'copilot':
            entries = self.parse_copilot_format(content)
        elif format_type == 'claude':
            entries = self.parse_claude_format(content)
        else:
            # Try all parsers
            entries.extend(self.parse_codex_format(content))
            entries.extend(self.parse_copilot_format(content))
            entries.extend(self.parse_claude_format(content))

        # Deduplicate
        unique_entries = []
        seen = set()
        for entry in entries:
            key = f"{entry.get('prompt', '')}_{entry.get('completion', '')}"
            if key not in seen and (entry.get('prompt') or entry.get('completion')):
                seen.add(key)
                unique_entries.append(entry)

        return unique_entries

    def scan_all_logs(self):
        """Scan all possible log locations"""
        all_entries = []

        # Custom log directories
        for service in ['codex', 'copilot', 'claude']:
            service_dir = self.log_dir / service
            if service_dir.exists():
                for log_file in service_dir.glob("**/*.log"):
                    print(f"Scanning {log_file}...")
                    with open(log_file, 'r', errors='ignore') as f:
                        content = f.read()
                        entries = self.parse_log_content(content, log_file)
                        all_entries.extend(entries)

        # VS Code extension logs
        vscode_paths = [
            Path.home() / "Library/Application Support/Code/logs",
            Path.home() / ".config/Code/logs",
            Path.home() / "AppData/Roaming/Code/logs"
        ]

        for vscode_path in vscode_paths:
            if vscode_path.exists():
                for log_file in vscode_path.rglob("*.log"):
                    if any(kw in str(log_file).lower() for kw in ['copilot', 'claude', 'github', 'anthropic']):
                        print(f"Scanning VS Code log: {log_file}")
                        with open(log_file, 'r', errors='ignore') as f:
                            content = f.read()
                            entries = self.parse_log_content(content, log_file)
                            all_entries.extend(entries)

        return all_entries

    def store_and_vectorize(self, entry):
        """Store interaction and create vector"""
        conn = sqlite3.connect(self.db_path)
        cursor = conn.cursor()

        # Create hash
        content = f"{entry.get('prompt', '')}{entry.get('completion', '')}"
        hash_val = hashlib.md5(content.encode()).hexdigest()

        # Check if exists
        cursor.execute("SELECT id FROM interactions WHERE hash = ?", (hash_val,))
        if cursor.fetchone():
            conn.close()
            return

        # Store interaction
        cursor.execute('''
            INSERT INTO interactions
            (timestamp, service, api_type, model, prompt, completion,
             temperature, max_tokens, tokens_used, hash)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
        ''', (
            entry.get('timestamp'),
            entry.get('service'),
            entry.get('api_type'),
            entry.get('model'),
            entry.get('prompt', ''),
            entry.get('completion', ''),
            entry.get('temperature'),
            entry.get('max_tokens'),
            entry.get('tokens_used'),
            hash_val
        ))

        interaction_id = cursor.lastrowid

        # Create vector
        full_text = f"{entry.get('service', '')} {entry.get('model', '')} Prompt: {entry.get('prompt', '')} Response: {entry.get('completion', '')}"
        vector = self.model.encode(full_text, convert_to_tensor=True).cpu().numpy()

        # Store vector
        cursor.execute('''
            INSERT INTO vectors (interaction_id, vector, dimension)
            VALUES (?, ?, ?)
        ''', (interaction_id, vector.tobytes(), len(vector)))

        conn.commit()
        conn.close()

    def process_all(self):
        """Main processing pipeline"""
        print("🔍 Scanning for Codex, Copilot, and Claude logs...")

        entries = self.scan_all_logs()
        print(f"📊 Found {len(entries)} total interactions")

        # Store and vectorize
        print("🧮 Vectorizing and storing...")
        for i, entry in enumerate(entries):
            if i % 10 == 0:
                print(f"  Processing {i}/{len(entries)}...")
            self.store_and_vectorize(entry)

        # Statistics
        conn = sqlite3.connect(self.db_path)
        cursor = conn.cursor()

        cursor.execute('''
            SELECT service, api_type, COUNT(*)
            FROM interactions
            GROUP BY service, api_type
        ''')
        stats = cursor.fetchall()

        conn.close()

        print("\n✅ Processing complete!")
        print("📈 Statistics by service:")
        for service, api_type, count in stats:
            print(f"  - {service} ({api_type}): {count}")

        return len(entries)

if __name__ == "__main__":
    processor = AILogProcessorComplete()
    processor.process_all()
PYTHON_SCRIPT

chmod +x "$AI_LOG_DIR/scripts/ai_log_processor_complete.py"

# Create proxy interceptor for real-time capture
cat << 'PROXY_SCRIPT' > "$AI_LOG_DIR/scripts/proxy_interceptor.py"
#!/usr/bin/env python3
"""
Proxy interceptor for capturing API calls to OpenAI, GitHub, and Anthropic
"""

from mitmproxy import http
import json
from pathlib import Path
from datetime import datetime

class APIInterceptor:
    def __init__(self):
        self.log_dir = Path.home() / "Documents/ai-logs/api-logs"
        self.log_dir.mkdir(parents=True, exist_ok=True)

    def request(self, flow: http.HTTPFlow) -> None:
        """Intercept and log API requests"""

        # Check if this is an AI API call
        if any(domain in flow.request.pretty_host for domain in [
            'api.openai.com',           # OpenAI/Codex
            'copilot-proxy.githubusercontent.com',  # Copilot
            'api.anthropic.com',         # Claude
            'api.github.com'             # GitHub
        ]):
            timestamp = datetime.now().isoformat()

            # Determine service
            if 'openai' in flow.request.pretty_host:
                service = 'codex'
            elif 'copilot' in flow.request.pretty_host or 'github' in flow.request.pretty_host:
                service = 'copilot'
            elif 'anthropic' in flow.request.pretty_host:
                service = 'claude'
            else:
                service = 'unknown'

            # Log request
            log_entry = {
                'timestamp': timestamp,
                'service': service,
                'type': 'request',
                'method': flow.request.method,
                'url': flow.request.pretty_url,
                'headers': dict(flow.request.headers),
                'body': flow.request.get_text()
            }

            # Save to service-specific log
            log_file = self.log_dir / f"{service}_{timestamp.split('T')[0]}.jsonl"
            with open(log_file, 'a') as f:
                f.write(json.dumps(log_entry) + '\n')

    def response(self, flow: http.HTTPFlow) -> None:
        """Intercept and log API responses"""

        if any(domain in flow.request.pretty_host for domain in [
            'api.openai.com', 'copilot-proxy.githubusercontent.com',
            'api.anthropic.com', 'api.github.com'
        ]):
            timestamp = datetime.now().isoformat()

            # Determine service
            if 'openai' in flow.request.pretty_host:
                service = 'codex'
            elif 'copilot' in flow.request.pretty_host or 'github' in flow.request.pretty_host:
                service = 'copilot'
            elif 'anthropic' in flow.request.pretty_host:
                service = 'claude'
            else:
                service = 'unknown'

            # Log response
            log_entry = {
                'timestamp': timestamp,
                'service': service,
                'type': 'response',
                'status_code': flow.response.status_code,
                'headers': dict(flow.response.headers),
                'body': flow.response.get_text()
            }

            # Save to log
            log_file = self.log_dir / f"{service}_{timestamp.split('T')[0]}.jsonl"
            with open(log_file, 'a') as f:
                f.write(json.dumps(log_entry) + '\n')

addons = [APIInterceptor()]
PROXY_SCRIPT

# Update VS Code settings
echo "⚙️ Updating VS Code settings for all services..."
python3 << 'EOF'
import json
from pathlib import Path

settings_paths = [
    Path.home() / "Library/Application Support/Code/User/settings.json",
    Path.home() / ".config/Code/User/settings.json",
]

for settings_file in settings_paths:
    if settings_file.exists():
        with open(settings_file, 'r') as f:
            settings = json.load(f)

        log_dir = str(Path.home() / "Documents/ai-logs")

        settings.update({
            # Claude
            "claudeCode.logging.level": "debug",
            "claudeCode.logging.file": f"{log_dir}/claude/claude-code.log",
            "claudeCode.logging.apiCalls": True,
            "claudeCode.logging.includePayloads": True,

            # Copilot/Codex
            "github.copilot.advanced": {
                "debug.overrideLogLevel": "verbose",
                "debug.saveLogToFile": True,
                "debug.logPath": f"{log_dir}/copilot/"
            },

            # Proxy for intercepting
            "http.proxy": "http://localhost:8080",
            "http.proxyStrictSSL": False,

            # Extension logging
            "extensions.logLevel": "trace",
        })

        with open(settings_file, 'w') as f:
            json.dump(settings, f, indent=4)

        print(f"✅ Updated {settings_file}")
        break
EOF

# Create start script for proxy
cat << 'START_PROXY' > "$AI_LOG_DIR/scripts/start_proxy.sh"
#!/bin/bash
echo "🔥 Starting API interceptor proxy on port 8080..."
echo "Configure VS Code to use proxy: http://localhost:8080"
mitmdump -s ~/Documents/ai-logs/scripts/proxy_interceptor.py --listen-port 8080
START_PROXY
chmod +x "$AI_LOG_DIR/scripts/start_proxy.sh"

# Add aliases
echo "
# AI Logging Commands (Codex, Copilot, Claude)
alias ai-process='python3 ~/Documents/ai-logs/scripts/ai_log_processor_complete.py'
alias ai-proxy='~/Documents/ai-logs/scripts/start_proxy.sh'
alias ai-stats='sqlite3 ~/Documents/ai-logs/ai_interactions.db \"SELECT service, api_type, COUNT(*) FROM interactions GROUP BY service, api_type;\"'
" >> ~/.zshrc

# Run initial processing
python3 "$AI_LOG_DIR/scripts/ai_log_processor_complete.py"

echo "
✅ ===== COMPLETE SETUP FOR CODEX, COPILOT & CLAUDE =====

📊 Services configured:
  • OpenAI Codex (code-davinci, code-cushman)
  • GitHub Copilot
  • Anthropic Claude

🎮 Commands:
  • ai-process - Process and vectorize all logs
  • ai-proxy   - Start interceptor proxy (optional)
  • ai-stats   - View statistics by service

📁 Logs structure:
  ~/Documents/ai-logs/
  ├── codex/      # OpenAI Codex logs
  ├── copilot/    # GitHub Copilot logs
  ├── claude/     # Claude logs
  ├── api-logs/   # Intercepted API calls
  └── vectors/    # Embeddings

🔄 Next: Restart VS Code and terminal
"
SETUP_SCRIPT

chmod +x ~/setup_ai_logging_complete.sh
~/setup_ai_logging_complete.sh
