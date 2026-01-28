# MarkdownCommands.spoon

Load markdown tables from a directory and expose them through a 2-level chooser.

## Features
- Scans a directory for `*.md` files containing a `Label | Description | Command` table.
- First chooser lists categories (one per file).
- Second chooser lists commands for the selected category.
- Optional right-click shows the command.
- Built-in option to create a new template file.
- Watches the directory and refreshes automatically on changes.

## Installation
Copy `MarkdownCommands.spoon` into your Hammerspoon `Spoons` directory.

## Usage
```lua
hs.loadSpoon("MarkdownCommands")
spoon.MarkdownCommands.watchDir = hs.configdir .. "/files"
spoon.MarkdownCommands:start()

spoon.MarkdownCommands:bindHotKeys({
  show = { { "ctrl", "alt" }, "s" }
})
```

## Configuration
- `watchDir` (string): Directory containing markdown files.
- `templateContent` (string): Template used when creating a new file.

## Methods
- `init()`: Prepare internal state (no watcher started).
- `start()`: Start watcher and load files.
- `show()`: Show the category chooser.
- `showCommands(category)`: Show commands for a specific category.
- `setWatchDir(path)`: Update directory and reload watcher.
- `bindHotKeys(mapping)`: Bind hotkeys (expects `mapping.show`).

## Markdown format
```markdown
| Label | Description | Command |
| --- | --- | --- |
| example-label | example description | echo "hello" |
```

Notes:
- The first two table lines are skipped (header + separator).
- Empty leading lines are ignored.
- Escaped pipes (`\|`) are supported inside cells.
