---
trigger: model_decision
description: "Use when importing, opening as a new project, or explicitly setting up OpenSpec in a repository. Check initialization and ask before adding OpenSpec files."
---

# OpenSpec Project Onboarding

- Apply this workflow when the user imports or onboards a project, asks to configure OpenSpec, or explicitly requests OpenSpec initialization. Do not initialize projects during unrelated coding tasks.
- Identify the exact independent project/repository root. If the workspace is an umbrella folder containing multiple independent projects, do not initialize the parent folder; if the target project is ambiguous, ask which one to use.
- Invoke the CLI as `openspec.cmd` on Windows PowerShell (where the `openspec` shim may be blocked by execution policy) or `openspec` on Linux/macOS. Check availability with `--version`. Do not change execution policy or install packages automatically.
- Check for `<project-root>/openspec/config.yaml` before doing anything. If it exists, treat the project as initialized; do not rerun `init` just because the project was opened or imported. Report the existing setup and use it.
- If the configuration is absent, tell the user that initialization will add project files and ask for approval. If the user already explicitly requested initialization, no extra confirmation is needed.
<!-- target:gemini -->
- After approval, run `init --tools antigravity "<project-root>"` with the platform CLI (`openspec.cmd` on Windows, `openspec` on Linux/macOS) for only the selected project (use `--tools github-copilot` only if the user explicitly requests Copilot, and do not add `--copilot-cloud` unless specifically asked to configure GitHub-hosted Copilot coding agent files).
- Verify that `openspec/config.yaml` and the generated Antigravity workflow files under `.agents/workflows/` and `.agents/skills/` (or `.github/prompts/` and `.github/skills/` when Copilot was requested) exist. Report the files added and remind the user that Antigravity may need a reload/restart before new commands or skills appear.
<!-- /target:gemini -->
<!-- target:copilot -->
- After approval, run `init --tools github-copilot "<project-root>"` with the platform CLI (`openspec.cmd` on Windows, `openspec` on Linux/macOS) for only the selected project (do not add `--copilot-cloud` unless specifically asked to configure GitHub-hosted Copilot coding agent files).
- Verify that `openspec/config.yaml` and the generated Copilot files under `.github/prompts/` and `.github/skills/` exist, and report the files added.
<!-- /target:copilot -->
- Never stage, commit, or initialize other projects without explicit user direction.
