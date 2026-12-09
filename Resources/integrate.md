# DeskVeil（静幕）Lock Screen Live Status — AI Agent Integration Guide

This file is bundled with **DeskVeil** (`DeskVeil.app`) so any AI coding agent can report privacy-safe live task status to DeskVeil's macOS lock screen.

## Helper Binary
- Default path: `/Applications/DeskVeil.app/Contents/MacOS/deskveil-status`
- Relative path: `../MacOS/deskveil-status`

## Method 1: Local Lifecycle Hooks (Zero Token Cost)
```bash
"/Applications/DeskVeil.app/Contents/MacOS/deskveil-status" running "<Short Title>" --id "<session-id>" --tool "<Tool Name>"
"/Applications/DeskVeil.app/Contents/MacOS/deskveil-status" waiting "<Short Title>" --id "<session-id>" --tool "<Tool Name>"
"/Applications/DeskVeil.app/Contents/MacOS/deskveil-status" done "<Short Title>" --id "<session-id>" --tool "<Tool Name>"
"/Applications/DeskVeil.app/Contents/MacOS/deskveil-status" fail "<Short Title>" --id "<session-id>" --tool "<Tool Name>"
"/Applications/DeskVeil.app/Contents/MacOS/deskveil-status" clear --id "<session-id>"
```

## Method 2: Local Stdio MCP Server
Register in your client's `mcp.json` / `mcp_config.json`:
```json
{
  "mcpServers": {
    "deskveil": {
      "command": "/Applications/DeskVeil.app/Contents/MacOS/deskveil-status",
      "args": ["mcp"]
    }
  }
}
```
Exposed tools:
- `update_lock_status(state: "running"|"waiting"|"done"|"failed", summary?: string, task_id?: string, tool?: string)`
- `clear_lock_status(task_id?: string)`

## Privacy
- Only pass concise summaries (max 44 chars; never secrets, keys, or full file paths).
- All state is stored locally at `~/Library/Application Support/local.deskveil.app/live-status/`.
