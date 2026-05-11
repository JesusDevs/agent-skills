#!/usr/bin/env bash
# ══════════════════════════════════════════════════════════════════════════════
# 🧠 Universal AI Agent Skills Installer
# ══════════════════════════════════════════════════════════════════════════════
# Detects all installed AI coding agents and installs curated skills to each.
# Supports: Claude Code, Kiro, Antigravity, Gemini CLI, Cursor, GitHub Copilot
#
# Compatible with macOS bash 3.2+ and Linux bash 4+
#
# Usage:
#   ./install.sh                    # Install all skills to all agents
#   ./install.sh --detect           # Show detected agents only
#   ./install.sh --skill NAME       # Install specific skill only
#   ./install.sh --agent NAME       # Install to specific agent only
#   ./install.sh --project DIR      # Also install to project-level agents
#   ./install.sh --uninstall        # Remove all installed skills
#   ./install.sh --list             # List available skills
#   ./install.sh --help             # Show this help
# ══════════════════════════════════════════════════════════════════════════════

set -euo pipefail

# ── Colors ──────────────────────────────────────────────────────────────────
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
MAGENTA='\033[0;35m'
CYAN='\033[0;36m'
BOLD='\033[1m'
DIM='\033[2m'
NC='\033[0m'

# ── Globals ─────────────────────────────────────────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_DIR="${SCRIPT_DIR}/skills"
INSTALLED_COUNT=0
SKIPPED_COUNT=0
ERROR_COUNT=0
FILTER_SKILL=""
FILTER_AGENT=""
PROJECT_DIR=""
ACTION="install"

# Agent storage (parallel arrays for bash 3.2 compat)
AGENT_NAMES=()
AGENT_PATHS=()

# ── Logging ─────────────────────────────────────────────────────────────────
log()      { echo -e "${BLUE}[INFO]${NC}  $*"; }
success()  { echo -e "${GREEN}[✓]${NC}     $*"; }
warn()     { echo -e "${YELLOW}[!]${NC}     $*"; }
err()      { echo -e "${RED}[✗]${NC}     $*"; }
header()   { echo -e "\n${BOLD}${MAGENTA}═══ $* ═══${NC}\n"; }
agent_ok() { echo -e "  ${GREEN}●${NC} ${BOLD}$1${NC} ${DIM}→ $2${NC}"; }
agent_no() { echo -e "  ${DIM}○ $1 — not found${NC}"; }

# ── Parse arguments ─────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
    case "$1" in
        --detect)    ACTION="detect"; shift ;;
        --list)      ACTION="list"; shift ;;
        --uninstall) ACTION="uninstall"; shift ;;
        --help|-h)   ACTION="help"; shift ;;
        --skill)     FILTER_SKILL="$2"; shift 2 ;;
        --agent)     FILTER_AGENT="$2"; shift 2 ;;
        --project)   PROJECT_DIR="$2"; shift 2 ;;
        *)           err "Unknown option: $1"; exit 1 ;;
    esac
done

# ── Banner ──────────────────────────────────────────────────────────────────
show_banner() {
    echo -e "${BOLD}${CYAN}"
    echo "  ╔══════════════════════════════════════════════════╗"
    echo "  ║     🧠 Universal AI Agent Skills Installer       ║"
    echo "  ║     v1.0.0                                       ║"
    echo "  ╚══════════════════════════════════════════════════╝"
    echo -e "${NC}"
}

# ── Help ────────────────────────────────────────────────────────────────────
show_help() {
    show_banner
    echo "Usage: ./install.sh [OPTIONS]"
    echo ""
    echo "Options:"
    echo "  --detect           Show detected agents (no install)"
    echo "  --list             List available skills"
    echo "  --skill NAME       Install only this skill"
    echo "  --agent NAME       Install to only this agent"
    echo "  --project DIR      Also install to project-level agents in DIR"
    echo "  --uninstall        Remove installed skills from all agents"
    echo "  --help, -h         Show this help"
    echo ""
    echo "Agents:  claude-code, kiro, antigravity, gemini-cli, cursor, github-copilot"
    local available_skills
    available_skills="$(ls -1 "${SKILLS_DIR}" 2>/dev/null | tr '\n' ', ' | sed 's/,$//')"
    echo "Skills:  ${available_skills}"
    echo ""
    echo "Examples:"
    echo "  ./install.sh                              # Install everything everywhere"
    echo "  ./install.sh --skill langgraph-python      # Only install LangGraph skill"
    echo "  ./install.sh --agent claude-code            # Only install to Claude Code"
    echo "  ./install.sh --project ~/my-project         # Include project-level agents"
}

# ── Agent Detection ─────────────────────────────────────────────────────────
add_agent() {
    AGENT_NAMES+=("$1")
    AGENT_PATHS+=("$2")
}

has_agent() {
    local name="$1"
    for a in "${AGENT_NAMES[@]}"; do
        if [[ "${a}" == "${name}" ]]; then
            return 0
        fi
    done
    return 1
}

get_agent_path() {
    local name="$1"
    for i in "${!AGENT_NAMES[@]}"; do
        if [[ "${AGENT_NAMES[$i]}" == "${name}" ]]; then
            echo "${AGENT_PATHS[$i]}"
            return 0
        fi
    done
    echo ""
}

detect_agents() {
    AGENT_NAMES=()
    AGENT_PATHS=()

    # ── Global agents (home directory) ──
    if [[ -d "${HOME}/.claude" ]]; then
        add_agent "claude-code" "${HOME}/.claude/skills"
    fi

    if [[ -d "${HOME}/.kiro" ]]; then
        add_agent "kiro" "${HOME}/.kiro/skills"
    fi

    if [[ -d "${HOME}/.gemini/antigravity" ]]; then
        add_agent "antigravity" "${HOME}/.gemini/antigravity/skills"
    fi

    if [[ -d "${HOME}/.gemini" ]]; then
        add_agent "gemini-cli" "${HOME}/.gemini/skills"
    fi

    # ── Project-level agents ──
    if [[ -n "${PROJECT_DIR}" ]]; then
        local pdir
        pdir="$(cd "${PROJECT_DIR}" 2>/dev/null && pwd || echo "")"
        if [[ -n "${pdir}" ]]; then
            if [[ -d "${pdir}/.cursor" ]]; then
                add_agent "cursor" "${pdir}/.cursor/rules"
            fi
            if [[ -d "${pdir}/.github" ]]; then
                add_agent "github-copilot" "${pdir}/.github/instructions"
            fi
            if [[ -d "${pdir}/.claude" ]]; then
                add_agent "claude-code-project" "${pdir}/.claude/skills"
            fi
            if [[ -d "${pdir}/.kiro" ]]; then
                add_agent "kiro-project" "${pdir}/.kiro/skills"
            fi
        fi
    fi
}

show_detected() {
    header "Agent Detection Results"

    local all_agents=("claude-code" "kiro" "antigravity" "gemini-cli" "cursor" "github-copilot")

    for name in "${all_agents[@]}"; do
        if has_agent "${name}"; then
            agent_ok "${name}" "$(get_agent_path "${name}")"
        else
            agent_no "${name}"
        fi
    done

    # Project-level variants
    if has_agent "claude-code-project"; then
        agent_ok "claude-code (project)" "$(get_agent_path "claude-code-project")"
    fi
    if has_agent "kiro-project"; then
        agent_ok "kiro (project)" "$(get_agent_path "kiro-project")"
    fi

    echo ""
    echo -e "  ${BOLD}Total: ${#AGENT_NAMES[@]} agent target(s) detected${NC}"
}

# ── Skill Listing ───────────────────────────────────────────────────────────
list_skills() {
    header "Available Skills"
    for skill_dir in "${SKILLS_DIR}"/*/; do
        if [[ -f "${skill_dir}/SKILL.md" ]]; then
            local name
            name="$(basename "${skill_dir}")"
            # Extract description from YAML frontmatter
            local desc
            desc="$(awk '/^---$/{c++;next} c==1 && /^description:/{sub(/^description: */, ""); gsub(/"/, ""); print; exit}' "${skill_dir}/SKILL.md" 2>/dev/null || echo "No description")"
            echo -e "  ${GREEN}●${NC} ${BOLD}${name}${NC}"
            echo -e "    ${DIM}${desc}${NC}"
            # Count files
            local file_count
            file_count="$(find "${skill_dir}" -type f | wc -l | tr -d ' ')"
            echo -e "    ${DIM}Files: ${file_count}${NC}"
            echo ""
        fi
    done
}

# ── Format Converters ───────────────────────────────────────────────────────

# Convert SKILL.md → .mdc (Cursor format)
convert_to_mdc() {
    local input_file="$1"

    # Extract description from frontmatter
    local desc
    desc="$(sed -n '/^---$/,/^---$/{ /^description:/{ s/^description: *//; s/^"//; s/"$//; p; } }' "${input_file}" 2>/dev/null || echo "")"

    # Write MDC frontmatter
    echo "---"
    echo "description: \"${desc}\""
    echo "globs: []"
    echo "alwaysApply: true"
    echo "---"
    echo ""
    # Output body (skip YAML frontmatter)
    awk 'BEGIN{c=0} /^---$/{c++;next} c>=2{print}' "${input_file}"
}

# Convert SKILL.md → .instructions.md (GitHub Copilot format)
convert_to_instructions() {
    local input_file="$1"

    echo "---"
    echo "applyTo: \"**/*\""
    echo "---"
    echo ""
    # Output body (skip YAML frontmatter)
    awk 'BEGIN{c=0} /^---$/{c++;next} c>=2{print}' "${input_file}"
}

# ── Install Logic ───────────────────────────────────────────────────────────
install_skill_to_agent() {
    local skill_name="$1"
    local skill_dir="$2"
    local agent_name="$3"
    local agent_path="$4"

    local skill_md="${skill_dir}/SKILL.md"
    if [[ ! -f "${skill_md}" ]]; then
        warn "No SKILL.md found in ${skill_dir}, skipping"
        SKIPPED_COUNT=$((SKIPPED_COUNT + 1))
        return
    fi

    case "${agent_name}" in
        cursor)
            # Convert to .mdc format
            local target="${agent_path}/${skill_name}.mdc"
            mkdir -p "${agent_path}"
            convert_to_mdc "${skill_md}" > "${target}"
            success "${skill_name} → ${agent_name} ${DIM}(${target})${NC}"
            INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
            ;;

        github-copilot)
            # Convert to .instructions.md format
            local target="${agent_path}/${skill_name}.instructions.md"
            mkdir -p "${agent_path}"
            convert_to_instructions "${skill_md}" > "${target}"
            success "${skill_name} → ${agent_name} ${DIM}(${target})${NC}"
            INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
            ;;

        *)
            # Standard SKILL.md format (Claude Code, Kiro, Antigravity, Gemini CLI)
            local target_dir="${agent_path}/${skill_name}"
            mkdir -p "${target_dir}"

            # Copy SKILL.md
            cp "${skill_md}" "${target_dir}/SKILL.md"

            # Copy supporting directories if they exist
            for subdir in scripts examples resources references; do
                if [[ -d "${skill_dir}/${subdir}" ]]; then
                    cp -r "${skill_dir}/${subdir}" "${target_dir}/"
                fi
            done

            success "${skill_name} → ${agent_name} ${DIM}(${target_dir})${NC}"
            INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
            ;;
    esac
}

install_all() {
    header "Installing Skills"

    if [[ ${#AGENT_NAMES[@]} -eq 0 ]]; then
        warn "No agents detected. Use --project DIR to include project-level agents."
        return
    fi

    for skill_dir in "${SKILLS_DIR}"/*/; do
        local skill_name
        skill_name="$(basename "${skill_dir}")"

        # Filter by skill name if specified
        if [[ -n "${FILTER_SKILL}" && "${skill_name}" != "${FILTER_SKILL}" ]]; then
            continue
        fi

        if [[ ! -f "${skill_dir}/SKILL.md" ]]; then
            continue
        fi

        log "Processing skill: ${BOLD}${skill_name}${NC}"

        for i in "${!AGENT_NAMES[@]}"; do
            local agent_name="${AGENT_NAMES[$i]}"
            local agent_path="${AGENT_PATHS[$i]}"

            # Filter by agent name if specified
            if [[ -n "${FILTER_AGENT}" ]]; then
                case "${agent_name}" in
                    *"${FILTER_AGENT}"*) ;;  # matches
                    *) continue ;;           # skip
                esac
            fi

            install_skill_to_agent "${skill_name}" "${skill_dir}" "${agent_name}" "${agent_path}"
        done
        echo ""
    done
}

# ── Uninstall Logic ─────────────────────────────────────────────────────────
uninstall_all() {
    header "Uninstalling Skills"

    for skill_dir in "${SKILLS_DIR}"/*/; do
        local skill_name
        skill_name="$(basename "${skill_dir}")"

        for i in "${!AGENT_NAMES[@]}"; do
            local agent_name="${AGENT_NAMES[$i]}"
            local agent_path="${AGENT_PATHS[$i]}"

            case "${agent_name}" in
                cursor)
                    local target="${agent_path}/${skill_name}.mdc"
                    if [[ -f "${target}" ]]; then
                        rm "${target}"
                        success "Removed ${skill_name} from ${agent_name}"
                    fi
                    ;;
                github-copilot)
                    local target="${agent_path}/${skill_name}.instructions.md"
                    if [[ -f "${target}" ]]; then
                        rm "${target}"
                        success "Removed ${skill_name} from ${agent_name}"
                    fi
                    ;;
                *)
                    local target_dir="${agent_path}/${skill_name}"
                    if [[ -d "${target_dir}" ]]; then
                        rm -rf "${target_dir}"
                        success "Removed ${skill_name} from ${agent_name}"
                    fi
                    ;;
            esac
        done
    done

    echo ""
    log "Uninstall complete."
}

# ── Summary ─────────────────────────────────────────────────────────────────
show_summary() {
    echo ""
    echo -e "${BOLD}═══════════════════════════════════════════════════${NC}"
    echo -e "  ${GREEN}✓ Installed:${NC} ${INSTALLED_COUNT}"
    echo -e "  ${YELLOW}⊘ Skipped:${NC}   ${SKIPPED_COUNT}"
    echo -e "  ${RED}✗ Errors:${NC}    ${ERROR_COUNT}"
    echo -e "${BOLD}═══════════════════════════════════════════════════${NC}"
    echo ""
    if [[ ${INSTALLED_COUNT} -gt 0 ]]; then
        echo -e "${GREEN}${BOLD}  ✨ Skills are ready! Your agents will auto-detect them.${NC}"
        echo ""
    fi
}

# ── Main ────────────────────────────────────────────────────────────────────
main() {
    show_banner
    detect_agents

    case "${ACTION}" in
        help)
            show_help
            ;;
        detect)
            show_detected
            ;;
        list)
            list_skills
            ;;
        install)
            show_detected
            install_all
            show_summary
            ;;
        uninstall)
            show_detected
            uninstall_all
            ;;
    esac
}

main
