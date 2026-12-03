<!-- generated from minimal-setup-SKILL.md v0.3.0 at release build; edit that file, not this one -->

# Setup skill for AI coding agents: one procedure, every agent's format (v0.3.0)

Give your agent the setup procedure for this repository. Copy the file for your agent into the project where the install will run, at the path in the middle column; most agents load that path on their own. Every file carries the same procedure, generated from [`minimal-setup-SKILL.md`](../minimal-setup-SKILL.md) at the root of this repository.

| Agent | Save it in your project as | File in this folder |
|---|---|---|
| Claude Code | `.claude/skills/minimal-setup/SKILL.md` | `claude-code-SKILL.md` |
| Cursor | `.cursor/rules/minimal-setup.mdc` | `cursor-minimal-setup.mdc` |
| GitHub Copilot | `.github/copilot-instructions.md` | `github-copilot-copilot-instructions.md` |
| Windsurf | `.windsurfrules` | `windsurf-windsurfrules` |
| Cline | `.clinerules` | `cline-clinerules` |
| RooCode | `.roo/rules/minimal-setup.md` | `roocode-minimal-setup.md` |
| Aider | `CONVENTIONS.md` and `.aider.conf.yml` | `aider-CONVENTIONS.md` and `aider-aider.conf.yml` |
| OpenCode | `AGENTS.md` | `opencode-AGENTS.md` |
| Codex | `AGENTS.md` | `codex-AGENTS.md` |
| Hermes | `SKILL.md` | `hermes-SKILL.md` |
| JetBrains Junie | `.junie/guidelines.md` | `jetbrains-junie-guidelines.md` |
| Google Antigravity | `skills/minimal-setup.md` | `antigravity-minimal-setup.md` |
| Kiro | `.kiro/steering/minimal-setup.md` | `kiro-minimal-setup.md` |

If your agent is not listed, any of the plain-markdown files works as a paste-ready brief.

Most of the middle-column paths are dotfiles, which Finder and a plain `ls` hide: use Cmd+Shift+. in Finder or `ls -la` in a shell. The Claude Code and Hermes files are byte-identical to the skill itself.

**Check the files.** From this folder: `shasum -a 256 -c SHA256SUMS` (on Linux: `sha256sum -c SHA256SUMS`).

**Save into a folder your agent can read.** On macOS an agent is often not allowed to read `~/Downloads`, `~/Desktop` or `~/Documents`; use a project folder elsewhere.

**(Not tested.)** No agent has followed the skill end to end yet, and none of these locations was tried against its agent here. Each follows that agent's usual convention; Antigravity's format is still evolving.
