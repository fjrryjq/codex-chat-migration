# Codex Chat Migration for Windows

[简体中文](README.zh-CN.md)

A small, dependency-free Windows tool for backing up and restoring local ChatGPT/Codex desktop task history when moving to another computer.

> [!IMPORTANT]
> This is an unofficial, best-effort migration tool. It is not made or supported by OpenAI. Keep the old computer and the backup until you have verified the restored tasks.

## What it does

- Backs up active and archived local Codex sessions.
- Includes the session index, local state databases, generated images, and recovery metadata used by the desktop app.
- Produces a timestamped folder and ZIP beside `备份.cmd`.
- Verifies every payload file with SHA-256 before restoring.
- Can save the destination computer's affected Codex state before overwriting it.
- Does **not** copy authentication tokens, device identifiers, browser profiles, or connector credentials.

## Requirements

- Windows 10 or Windows 11.
- Windows PowerShell 5.1 or later.
- ChatGPT/Codex desktop installed on the source computer.
- The app must be fully closed, including its system-tray process, during backup and restore.

No third-party packages are required.

## Files

| File | Purpose |
| --- | --- |
| `备份.cmd` | Double-click backup launcher. Saves the backup beside itself. |
| `恢复.cmd` | Double-click restore launcher with interactive backup, overwrite, and rollback choices. |
| `codex-chat-migration.ps1` | PowerShell implementation used by both launchers. |
| `README.zh-CN.md` | Simplified Chinese documentation. |

Keep the two CMD files and the PowerShell script in the same folder.

## Back up the old computer

1. Put the three scripts in a trusted folder or removable drive.
2. Fully exit ChatGPT/Codex. Check the system tray as well.
3. Double-click `备份.cmd`.
4. Wait for `Backup complete`.

The launcher creates both of these beside itself:

```text
codex-chat-backup-YYYYMMDD-HHMMSS\
codex-chat-backup-YYYYMMDD-HHMMSS.zip
```

Move the ZIP together with `恢复.cmd` and `codex-chat-migration.ps1` to the new computer. Copy any repositories, project folders, and files referenced by your chats separately.

## Restore on the new computer

1. Install ChatGPT/Codex, preferably without creating new local tasks first.
2. Put the backup ZIP, `恢复.cmd`, and `codex-chat-migration.ps1` in one folder.
3. Fully exit ChatGPT/Codex, including the system tray.
4. Double-click `恢复.cmd`.
5. Select a backup when more than one ZIP is present.
6. Choose whether existing sessions may be overwritten:
   - `N`: stop if local sessions already exist. Recommended for normal migration.
   - `Y`: force the restore and allow existing session metadata to be overwritten.
7. Choose whether to save the destination computer's affected state before restoring:
   - Save under the user profile.
   - Save beside `恢复.cmd`.
   - Save under a custom parent folder.
   - Skip saving. This removes the script's rollback path for overwritten state.
8. Start ChatGPT/Codex and sign in normally. Do not copy `auth.json` from the old computer.

The default pre-restore snapshot location is:

```text
C:\Users\<username>\.codex.pre-restore-YYYYMMDD-HHMMSS
```

Only destination items affected by the incoming payload are saved there; it is not a complete copy of every file under `.codex`.

## Command-line usage

Back up to the current script directory:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Backup `
  -DestinationRoot .
```

Restore safely and stop if sessions already exist:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Restore `
  -Source .\codex-chat-backup-YYYYMMDD-HHMMSS.zip
```

Force restore and save the affected previous state under a custom parent folder:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Restore `
  -Source .\codex-chat-backup-YYYYMMDD-HHMMSS.zip `
  -Force `
  -RollbackParent D:\CodexRollback
```

To force restore without saving the previous affected state, use `-Force -SkipRollback`.

If `CODEX_HOME` is set, the script uses it. Otherwise it uses `%USERPROFILE%\.codex`. You can override it with `-CodexHome`.

## Backup contents

When present, the payload includes:

- `sessions/`
- `archived_sessions/`
- `history-sync-backups/`
- `session_index.jsonl`
- `sqlite/`
- `state_*.sqlite*`
- `.codex-global-state.json*`
- `generated_images/`
- `visualizations/`

The following are intentionally excluded:

- `auth.json`
- `.sandbox-secrets/`
- `cap_sid`
- `installation_id`
- Browser profiles and connector credentials
- Repository and project files outside `CODEX_HOME`

## Security and limitations

- The ZIP contains conversation text, local paths, and possibly generated images. Store it on encrypted or otherwise trusted storage.
- This tool migrates local files; it does not call an official import API.
- Desktop app storage formats can change. Restoring to the same or a newer compatible app version is safest.
- Absolute paths recorded in old tasks may still point to locations from the old computer.
- Project files, Git repositories, attachments stored elsewhere, and external connected-app data must be migrated separately.
- Do not delete the source computer's data until the restored task list and important conversations have been checked.

## Troubleshooting

### “Codex/ChatGPT is still running”

Exit the app from the system tray and run the launcher again from a separate Explorer or PowerShell window.

### “No codex-chat-backup-*.zip file was found”

Put the ZIP beside `恢复.cmd`, or extract a backup so that `manifest.json` and `payload/` are beside the restore launcher.

### The destination already has local sessions

Use the safe default to stop, review the destination tasks, and rerun only when ready. The interactive restore launcher can enable force restore and choose a snapshot location.

### Restored tasks refer to missing files

Copy the original repositories and project folders separately, ideally to the same paths used on the old computer.
