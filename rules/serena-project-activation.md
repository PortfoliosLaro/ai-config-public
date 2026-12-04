---
trigger: model_decision
description: "Use when starting a coding task in a repository, switching projects, or deciding when to use the Serena MCP server for semantic code analysis and symbol-level edits."
---

# Serena MCP Usage & Project Activation

## When to use Serena vs. native tools

- **Use Serena** for semantic code navigation and symbol-level refactoring in codebases (especially Java, TypeScript/Angular, Python): finding references (`find_referencing_symbols`), implementations (`find_implementations`), declarations, diagnostics, renaming symbols, or inspecting/editing specific methods in large files (>300 lines) without loading the whole file.
<!-- target:gemini -->
- **Prefer native tools** (`read_file`, `edit_file`, search/grep) for XML, `pom.xml`, `.properties`, JSON, Markdown, shell scripts, or small targeted edits in already-located files where LSP cold start adds overhead without benefit.
<!-- /target:gemini -->
<!-- target:copilot -->
- **Prefer native tools** (file read/edit/search tools) for XML, `pom.xml`, `.properties`, JSON, Markdown, shell scripts, or small targeted edits in already-located files where LSP cold start adds overhead without benefit.
<!-- /target:copilot -->
- Do not activate Serena for general questions that do not involve working with repository code.

## Project activation

- Identify the exact independent repository/project directory relevant to the request. In multi-project workspaces, do not assume the workspace root is the project root; ask the user if ambiguous.
- If the active project already matches the target repository (e.g. via `--project-from-cwd`), use Serena directly without redundant handshake calls. Call `activate_project` only when switching projects or when no project is active; call `initial_instructions` only if you need the workflow reference.
- Do not modify per-project `.gitignore` files for `.serena/`; Serena metadata is stored outside repositories (`project_serena_folder_location`) or ignored via the user's global Git ignore (`core.excludesfile`). If `.serena/` appears untracked in `git status`, warn the user to verify their global gitignore instead of editing the project's `.gitignore`.
- If Serena is unavailable or activation fails, report that explicitly. Do not claim Serena-backed analysis was performed.
