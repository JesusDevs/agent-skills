#!/usr/bin/env bash
# =============================================================================
# LangGraph Python Skill — Auto-Installer
# =============================================================================
# Installs all dependencies needed to run LangGraph-based projects.
# Usage: bash scripts/install.sh [--with-ollama] [--with-langfuse] [--with-postgres]
#
# Flags:
#   --with-ollama    Install Ollama for local LLM inference
#   --with-langfuse  Install Langfuse SDK for observability
#   --with-postgres  Install PostgreSQL checkpointer for production persistence
#   --full           Install everything (ollama + langfuse + postgres)
#   --dry-run        Show what would be installed without installing
# =============================================================================

set -euo pipefail

# Colors
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
CYAN='\033[0;36m'
NC='\033[0m' # No Color

# Flags
WITH_OLLAMA=false
WITH_LANGFUSE=false
WITH_POSTGRES=false
DRY_RUN=false

for arg in "$@"; do
    case $arg in
        --with-ollama)  WITH_OLLAMA=true ;;
        --with-langfuse) WITH_LANGFUSE=true ;;
        --with-postgres) WITH_POSTGRES=true ;;
        --full)         WITH_OLLAMA=true; WITH_LANGFUSE=true; WITH_POSTGRES=true ;;
        --dry-run)      DRY_RUN=true ;;
        -h|--help)
            echo "Usage: bash scripts/install.sh [OPTIONS]"
            echo ""
            echo "Options:"
            echo "  --with-ollama    Install Ollama for local LLM inference"
            echo "  --with-langfuse  Install Langfuse SDK for observability"
            echo "  --with-postgres  Install PostgreSQL checkpointer"
            echo "  --full           Install everything"
            echo "  --dry-run        Show what would be installed"
            exit 0
            ;;
    esac
done

echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║   🧠 LangGraph Python Skill — Auto-Installer    ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
echo ""

# ─── Check Python ─────────────────────────────────────────────────────────────
echo -e "${BLUE}[1/6]${NC} Checking Python..."
if command -v python3 &> /dev/null; then
    PY_VERSION=$(python3 --version 2>&1)
    echo -e "  ${GREEN}✓${NC} Found: $PY_VERSION"
else
    echo -e "  ${RED}✗${NC} Python 3 not found. Please install Python 3.10+"
    exit 1
fi

# ─── Check pip / uv ──────────────────────────────────────────────────────────
echo -e "${BLUE}[2/6]${NC} Checking package manager..."
USE_UV=false
if command -v uv &> /dev/null; then
    echo -e "  ${GREEN}✓${NC} Found: uv (fast installer)"
    USE_UV=true
    INSTALL_CMD="uv pip install"
elif command -v pip3 &> /dev/null; then
    echo -e "  ${GREEN}✓${NC} Found: pip3"
    INSTALL_CMD="pip3 install"
elif command -v pip &> /dev/null; then
    echo -e "  ${GREEN}✓${NC} Found: pip"
    INSTALL_CMD="pip install"
else
    echo -e "  ${RED}✗${NC} No pip or uv found. Please install pip."
    exit 1
fi

# ─── Core Dependencies ───────────────────────────────────────────────────────
CORE_PACKAGES=(
    "langgraph>=1.2"
    "langchain-core>=0.3"
    "langchain>=0.3"
    "langchain-anthropic"
    "langchain-openai"
    "langchain-community"
    "pydantic>=2.0"
)

OPTIONAL_PACKAGES=()

if $WITH_LANGFUSE; then
    OPTIONAL_PACKAGES+=("langfuse")
fi

if $WITH_POSTGRES; then
    OPTIONAL_PACKAGES+=("langgraph-checkpoint-postgres" "psycopg[binary]")
fi

echo -e "${BLUE}[3/6]${NC} Core packages to install:"
for pkg in "${CORE_PACKAGES[@]}"; do
    echo -e "  ${YELLOW}→${NC} $pkg"
done

if [ ${#OPTIONAL_PACKAGES[@]} -gt 0 ]; then
    echo -e "${BLUE}[3/6]${NC} Optional packages:"
    for pkg in "${OPTIONAL_PACKAGES[@]}"; do
        echo -e "  ${YELLOW}→${NC} $pkg"
    done
fi

if $DRY_RUN; then
    echo ""
    echo -e "${YELLOW}[DRY RUN] No packages installed.${NC}"
    exit 0
fi

# ─── Install Core ─────────────────────────────────────────────────────────────
echo ""
echo -e "${BLUE}[4/6]${NC} Installing core packages..."
$INSTALL_CMD "${CORE_PACKAGES[@]}"
echo -e "  ${GREEN}✓${NC} Core packages installed"

# ─── Install Optional ─────────────────────────────────────────────────────────
if [ ${#OPTIONAL_PACKAGES[@]} -gt 0 ]; then
    echo -e "${BLUE}[5/6]${NC} Installing optional packages..."
    $INSTALL_CMD "${OPTIONAL_PACKAGES[@]}"
    echo -e "  ${GREEN}✓${NC} Optional packages installed"
else
    echo -e "${BLUE}[5/6]${NC} No optional packages selected (use --full for all)"
fi

# ─── Ollama ───────────────────────────────────────────────────────────────────
if $WITH_OLLAMA; then
    echo -e "${BLUE}[6/6]${NC} Checking Ollama..."
    if command -v ollama &> /dev/null; then
        echo -e "  ${GREEN}✓${NC} Ollama already installed"
        echo -e "  ${YELLOW}→${NC} To pull a model: ollama pull llama3"
        echo -e "  ${YELLOW}→${NC} To pull Hermes: ollama pull openhermes"
    else
        echo -e "  ${YELLOW}→${NC} Installing Ollama..."
        if [[ "$OSTYPE" == "darwin"* ]]; then
            # macOS
            if command -v brew &> /dev/null; then
                brew install ollama
            else
                curl -fsSL https://ollama.com/install.sh | sh
            fi
        else
            # Linux
            curl -fsSL https://ollama.com/install.sh | sh
        fi
        echo -e "  ${GREEN}✓${NC} Ollama installed"
        echo -e "  ${YELLOW}→${NC} Run: ollama serve"
        echo -e "  ${YELLOW}→${NC} Then: ollama pull llama3"
    fi

    # Install langchain-ollama
    $INSTALL_CMD "langchain-ollama"
    echo -e "  ${GREEN}✓${NC} langchain-ollama installed"
else
    echo -e "${BLUE}[6/6]${NC} Ollama skipped (use --with-ollama to install)"
fi

# ─── Verification ─────────────────────────────────────────────────────────────
echo ""
echo -e "${CYAN}╔══════════════════════════════════════════════════╗${NC}"
echo -e "${CYAN}║              ✅ Installation Complete             ║${NC}"
echo -e "${CYAN}╚══════════════════════════════════════════════════╝${NC}"
echo ""
echo -e "${GREEN}Verifying installation...${NC}"

python3 -c "
import langgraph
from langgraph.graph import StateGraph, START, END
print(f'  ✓ langgraph {langgraph.__version__}')
" 2>/dev/null || echo -e "  ${RED}✗ langgraph import failed${NC}"

python3 -c "
import langchain_core
print(f'  ✓ langchain-core {langchain_core.__version__}')
" 2>/dev/null || echo -e "  ${RED}✗ langchain-core import failed${NC}"

python3 -c "
import langchain_anthropic
print('  ✓ langchain-anthropic')
" 2>/dev/null || echo -e "  ${YELLOW}⚠ langchain-anthropic not available${NC}"

python3 -c "
import langchain_openai
print('  ✓ langchain-openai')
" 2>/dev/null || echo -e "  ${YELLOW}⚠ langchain-openai not available${NC}"

if $WITH_LANGFUSE; then
    python3 -c "
import langfuse
print('  ✓ langfuse')
" 2>/dev/null || echo -e "  ${YELLOW}⚠ langfuse not available${NC}"
fi

if $WITH_OLLAMA; then
    python3 -c "
import langchain_ollama
print('  ✓ langchain-ollama')
" 2>/dev/null || echo -e "  ${YELLOW}⚠ langchain-ollama not available${NC}"
fi

echo ""
echo -e "${GREEN}🚀 Ready to build LangGraph agents!${NC}"
echo ""
echo -e "Next steps:"
echo -e "  1. Set API keys:  export ANTHROPIC_API_KEY=sk-..."
echo -e "  2. Or use Ollama: ollama serve && ollama pull llama3"
echo -e "  3. Read the skill: cat SKILL.md"
echo -e "  4. Run examples:  python3 examples/supervisor_example.py"
