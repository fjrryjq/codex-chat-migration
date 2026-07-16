# Windows Codex 本地聊天迁移工具

[English](README.md)

一个无需第三方依赖的 Windows 小工具，用于更换电脑时备份和恢复 ChatGPT/Codex 桌面端的本地任务与聊天记录。

> [!IMPORTANT]
> 这是非官方、尽力而为的迁移工具，并非 OpenAI 制作或支持。确认新电脑上的任务和重要聊天恢复正常前，请保留旧电脑和备份文件。

## 功能

- 备份当前及已归档的本地 Codex 会话。
- 包含桌面端使用的会话索引、本地状态数据库、生成图片和恢复元数据。
- 在 `备份.cmd` 所在目录生成带时间戳的文件夹及 ZIP。
- 恢复前通过 SHA-256 校验备份中的每个数据文件。
- 覆盖前可选择保存新电脑上受影响的 Codex 原状态。
- 不复制登录令牌、设备标识、浏览器配置或连接器凭据。

## 运行要求

- Windows 10 或 Windows 11。
- Windows PowerShell 5.1 或更高版本。
- 旧电脑已安装 ChatGPT/Codex 桌面端。
- 备份和恢复时必须完全退出应用，包括系统托盘中的后台进程。

不需要安装任何第三方软件包。

## 文件说明

| 文件 | 用途 |
| --- | --- |
| `备份.cmd` | 双击执行备份；备份保存在它所在的目录。 |
| `恢复.cmd` | 双击执行恢复；可交互选择备份、是否覆盖和原状态保存位置。 |
| `codex-chat-migration.ps1` | 两个 CMD 调用的 PowerShell 实现。 |
| `README.md` | 英文说明。 |

两个 CMD 和 PowerShell 脚本必须放在同一目录。

## 在旧电脑上备份

1. 将三个脚本放入可信目录或移动硬盘。
2. 完全退出 ChatGPT/Codex，同时检查系统托盘。
3. 双击 `备份.cmd`。
4. 等待窗口显示 `Backup complete`。

脚本会在 `备份.cmd` 旁生成：

```text
codex-chat-backup-YYYYMMDD-HHMMSS\
codex-chat-backup-YYYYMMDD-HHMMSS.zip
```

将 ZIP、`恢复.cmd` 和 `codex-chat-migration.ps1` 一起复制到新电脑。聊天引用的代码仓库、项目目录及其他文件需要另外迁移。

## 在新电脑上恢复

1. 安装 ChatGPT/Codex，最好先不要创建新的本地任务。
2. 将备份 ZIP、`恢复.cmd` 和 `codex-chat-migration.ps1` 放在同一目录。
3. 完全退出 ChatGPT/Codex，包括系统托盘进程。
4. 双击 `恢复.cmd`。
5. 同目录存在多个备份时，选择需要恢复的 ZIP。
6. 选择是否允许覆盖已有会话：
   - `N`：发现本地已有会话就停止；正常迁移建议选择此项。
   - `Y`：强制恢复，允许覆盖已有会话元数据。
7. 选择是否在恢复前保存新电脑上受影响的原状态：
   - 保存到用户目录。
   - 保存到 `恢复.cmd` 所在目录。
   - 保存到自定义父目录。
   - 不保存；被覆盖状态将无法通过本脚本回退。
8. 启动 ChatGPT/Codex 并正常登录。不要从旧电脑复制 `auth.json`。

原状态的默认保存位置为：

```text
C:\Users\<用户名>\.codex.pre-restore-YYYYMMDD-HHMMSS
```

这里只保存本次恢复会影响的目标项目，并非完整复制 `.codex` 下的全部文件。

## 命令行用法

备份到脚本所在目录：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Backup `
  -DestinationRoot .
```

安全恢复；目标已有会话时停止：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Restore `
  -Source .\codex-chat-backup-YYYYMMDD-HHMMSS.zip
```

强制恢复，并把受影响的原状态保存到自定义父目录：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass `
  -File .\codex-chat-migration.ps1 `
  -Mode Restore `
  -Source .\codex-chat-backup-YYYYMMDD-HHMMSS.zip `
  -Force `
  -RollbackParent D:\CodexRollback
```

如需强制恢复且不保存受影响的原状态，可使用 `-Force -SkipRollback`。

如果设置了 `CODEX_HOME`，脚本会使用该路径；否则使用 `%USERPROFILE%\.codex`。也可以通过 `-CodexHome` 指定其他位置。

## 备份内容

存在时，数据包会包含：

- `sessions/`
- `archived_sessions/`
- `history-sync-backups/`
- `session_index.jsonl`
- `sqlite/`
- `state_*.sqlite*`
- `.codex-global-state.json*`
- `generated_images/`
- `visualizations/`

以下内容会被主动排除：

- `auth.json`
- `.sandbox-secrets/`
- `cap_sid`
- `installation_id`
- 浏览器配置和连接器凭据
- `CODEX_HOME` 之外的代码仓库及项目文件

## 安全提醒与限制

- ZIP 中包含聊天正文、本地路径，并可能包含生成图片，应保存在加密或其他可信存储中。
- 本工具迁移本地文件，不会调用官方导入 API。
- 桌面端的存储格式可能变化，恢复到相同版本或较新的兼容版本最稳妥。
- 旧任务记录的绝对路径可能仍指向旧电脑上的位置。
- 项目文件、Git 仓库、保存在其他位置的附件及外部连接器数据需要分别迁移。
- 确认新电脑上的任务列表和重要会话无误前，不要删除旧电脑上的数据。

## 常见问题

### 提示“Codex/ChatGPT is still running”

从系统托盘彻底退出应用，然后通过资源管理器或独立 PowerShell 窗口重新运行 CMD。

### 提示“No codex-chat-backup-*.zip file was found”

将 ZIP 放到 `恢复.cmd` 旁边；也可以解压备份，让 `manifest.json` 和 `payload/` 与恢复脚本位于同一目录。

### 新电脑已经存在本地会话

建议先选择安全模式停止恢复，检查新电脑任务后再决定。恢复脚本可以交互启用强制覆盖，并选择恢复前原状态的保存位置。

### 恢复后的任务提示文件不存在

需要另外复制旧电脑上的代码仓库和项目目录；如果可以，尽量保持与旧电脑相同的路径。
