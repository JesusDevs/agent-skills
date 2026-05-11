# 🧠 Universal AI Agent Skills

> **One repo. One command. Every AI coding agent.**

Auto-detects and installs curated skills to **all** your AI coding agents simultaneously.

```bash
git clone https://github.com/YOUR_USERNAME/agent-skills.git
cd agent-skills
./install.sh
```

## Supported Agents

| Agent | Global | Project | Format |
|-------|--------|---------|--------|
| **Claude Code** | `~/.claude/skills/` | `.claude/skills/` | SKILL.md |
| **Kiro** | `~/.kiro/skills/` | `.kiro/skills/` | SKILL.md |
| **Antigravity** | `~/.gemini/antigravity/skills/` | `.agents/skills/` | SKILL.md |
| **Gemini CLI** | `~/.gemini/skills/` | `.gemini/skills/` | SKILL.md |
| **Cursor** | — | `.cursor/rules/` | .mdc |
| **GitHub Copilot** | — | `.github/instructions/` | .instructions.md |

## Available Skills

| Skill | Description | Tags |
|-------|-------------|------|
| **langgraph-python** | LangGraph framework for multi-agent systems — Graph API, Supervisor pattern, 7 error-handling strategies, persistence, streaming, HITL | `langgraph` `multi-agent` `python` |
| **playwright-agent** | Playwright Agent CLI for browser automation, test debugging, session management, network mocking, tracing | `playwright` `browser` `testing` |

## Usage

```bash
# Install ALL skills to ALL detected agents
./install.sh

# See which agents are detected
./install.sh --detect

# List available skills
./install.sh --list

# Install only one skill
./install.sh --skill langgraph-python

# Install to only one agent
./install.sh --agent claude-code

# Also install to project-level agents (Cursor, Copilot)
./install.sh --project ~/my-project

# Remove everything
./install.sh --uninstall
```

## How It Works

```
┌─────────────────────────────────────────────────────┐
│                  agent-skills/                       │
│                                                      │
│   skills/                   install.sh               │
│   ├── langgraph-python/        │                     │
│   │   └── SKILL.md  ──────────►├─► Claude Code       │
│   │                            ├─► Kiro              │
│   └── playwright-agent/       ├─► Antigravity        │
│       └── SKILL.md  ──────────►├─► Gemini CLI        │
│                                ├─► Cursor (.mdc)     │
│                                └─► Copilot (.md)     │
└─────────────────────────────────────────────────────┘
```

### Format Adaptation

The installer automatically converts the canonical `SKILL.md` format:

- **Claude Code / Kiro / Antigravity / Gemini CLI**: Copies `SKILL.md` as-is (native format)
- **Cursor**: Converts to `.mdc` with `description`, `globs`, `alwaysApply` frontmatter
- **GitHub Copilot**: Converts to `.instructions.md` with `applyTo` frontmatter

## Adding Your Own Skills

### 1. Create the skill directory

```bash
mkdir -p skills/my-new-skill
```

### 2. Create SKILL.md

```markdown
---
name: my-new-skill
description: A clear description of what this skill does and when to use it.
version: 1.0.0
author: your-name
tags:
  - category1
  - category2
---

# My New Skill

## Overview
What this skill teaches agents to do.

## Instructions
Step-by-step guidance for the agent.

## Examples
Input/output examples.
```

### 3. Install

```bash
./install.sh --skill my-new-skill
```

### 4. (Optional) Add supporting files

```
skills/my-new-skill/
├── SKILL.md           # Required
├── scripts/           # Optional: helper scripts
├── examples/          # Optional: reference implementations
└── resources/         # Optional: templates, data files
```

## Contributing

1. Fork this repo
2. Add your skill to `skills/`
3. Update `registry.json`
4. Submit a PR

### Skill Quality Guidelines

- **Focused**: One skill = one domain of expertise
- **Actionable**: Include code snippets agents can use directly
- **Complete**: Cover setup, usage, common patterns, and error handling
- **Tested**: Verify your skill works with at least 2 agents

## Architecture

```
agent-skills/
├── install.sh           # Universal installer (bash)
├── registry.json        # Skill catalog + agent definitions
├── README.md            # This file
└── skills/              # Canonical skill sources
    ├── langgraph-python/
    │   ├── SKILL.md     # 36KB comprehensive reference
    │   ├── scripts/     # Environment setup helpers
    │   └── examples/    # Supervisor pattern, channel configs
    └── playwright-agent/
        └── SKILL.md     # CLI reference for browser automation
```

## Roadmap

- [ ] `install.sh --update` — Pull latest skills from GitHub
- [ ] `install.sh --add URL` — Install skill from GitHub URL
- [ ] Homebrew formula (`brew install agent-skills`)
- [ ] npm package (`npx agent-skills install`)
- [ ] Web UI for browsing/previewing skills
- [ ] Skill versioning and update notifications
- [ ] Community skill marketplace

## License

MIT

---

*Built for developers who use multiple AI coding agents and want consistent, high-quality context across all of them.*
