--- === MarkdownCommands ===
---
--- Load markdown tables from a directory and expose them through a 2-level chooser.
---

local obj = {}
obj.__index = obj

-- Metadata
obj.name = "MarkdownCommands"
obj.version = "1.0"
obj.author = "Jesus Perez"
obj.homepage = "https://github.com/txuselo/markdown-commands"
obj.license = "MIT - https://opensource.org/licenses/MIT"

--------------------------------------------------------------------------------
-- Configuration
--------------------------------------------------------------------------------

--- MarkdownCommands.watchDir
--- Variable
--- Directory that contains markdown files with command tables.
obj.watchDir = nil

--- MarkdownCommands.templateContent
--- Variable
--- Template content for new markdown command files.
obj.templateContent = table.concat({
    "| Label | Description | Command |",
    "| --- | --- | --- |",
    "| example-label | example description | echo \"hello\" |",
    "",
}, "\n")

--------------------------------------------------------------------------------
-- Internal
--------------------------------------------------------------------------------

obj._watcher = nil
obj._categories = {}
obj._categoryChooser = nil
obj._commandChooser = nil
obj._lastCategory = nil
obj._logger = hs.logger.new("MarkdownCommands")

--------------------------------------------------------------------------------
-- Utilities
--------------------------------------------------------------------------------

local function trim(s)
    return (s:gsub("^%s*(.-)%s*$", "%1"))
end

local function splitPipeRow(line)
    local cells = {}
    local current = ""
    local i = 1

    while i <= #line do
        local ch = line:sub(i, i)
        if ch == "\\" and i < #line then
            local nextCh = line:sub(i + 1, i + 1)
            if nextCh == "|" then
                current = current .. "|"
                i = i + 2
            else
                current = current .. ch
                i = i + 1
            end
        elseif ch == "|" then
            table.insert(cells, current)
            current = ""
            i = i + 1
        else
            current = current .. ch
            i = i + 1
        end
    end

    table.insert(cells, current)

    local first = 1
    local last = #cells
    if trim(cells[1] or "") == "" then first = 2 end
    if trim(cells[last] or "") == "" then last = last - 1 end

    local cleaned = {}
    for idx = first, last do
        cleaned[#cleaned + 1] = trim(cells[idx] or "")
    end

    return cleaned
end

local function parseRow(line)
    local cells = splitPipeRow(line)
    if #cells < 3 then return nil end

    local label = cells[1]
    local description = cells[2]
    local command = cells[3]

    if #cells > 3 then
        local extras = {}
        for i = 4, #cells do
            extras[#extras + 1] = cells[i]
        end
        if #extras > 0 then
            command = command .. " | " .. table.concat(extras, " | ")
        end
    end

    if label == "" and description == "" and command == "" then
        return nil
    end

    return {
        label = label,
        description = description,
        command = command,
    }
end

--------------------------------------------------------------------------------
-- Data Loading
--------------------------------------------------------------------------------

--- MarkdownCommands:_parseFile(path)
--- Method
--- Parse a markdown table file and return entries.
---
--- Parameters:
---  * path - A string path to a markdown file.
---
--- Returns:
---  * A table of entries ({ label, description, command }).
function obj:_parseFile(path)
    local entries = {}
    local headerSkipped = 0

    for line in io.lines(path) do
        local trimmed = trim(line)
        if trimmed == "" and headerSkipped == 0 then
            goto continue
        end

        if headerSkipped < 2 and trimmed:sub(1, 1) == "|" then
            headerSkipped = headerSkipped + 1
            goto continue
        end

        local row = parseRow(line)
        if row then
            entries[#entries + 1] = row
        end

        ::continue::
    end

    return entries
end

--- MarkdownCommands:_loadFiles()
--- Method
--- Load all markdown files from watchDir into the category cache.
function obj:_loadFiles()
    if not self.watchDir then
        self._logger.e("watchDir not set")
        return
    end

    local categories = {}

    for file in hs.fs.dir(self.watchDir) do
        if file and file:sub(-3) == ".md" then
            local name = file:sub(1, -4)
            local path = self.watchDir .. "/" .. file
            local entries = self:_parseFile(path)
            if #entries > 0 then
                categories[name] = entries
            end
        end
    end

    self._categories = categories
end

--- MarkdownCommands:_categoryChoices()
--- Method
--- Build chooser choices for categories.
function obj:_categoryChoices()
    local choices = {}
    for name, entries in pairs(self._categories) do
        choices[#choices + 1] = {
            text = name,
            subText = tostring(#entries) .. " commands",
            id = name,
        }
    end

    table.sort(choices, function(a, b) return a.text < b.text end)

    choices[#choices + 1] = {
        text = "New command file…",
        subText = "Create a new markdown template",
        id = "__new__",
    }
    return choices
end

--- MarkdownCommands:_commandChoices(category)
--- Method
--- Build chooser choices for a category.
---
--- Parameters:
---  * category - A string category name.
function obj:_commandChoices(category)
    local entries = self._categories[category] or {}
    local choices = {}

    for _, entry in ipairs(entries) do
        choices[#choices + 1] = {
            text = entry.label,
            subText = entry.description,
            command = entry.command,
        }
    end

    return choices
end

--------------------------------------------------------------------------------
-- Choosers
--------------------------------------------------------------------------------

--- MarkdownCommands:_ensureChoosers()
--- Method
--- Prepare choosers if they are not initialized.
function obj:_ensureChoosers()
    if not self._categoryChooser then
        self._categoryChooser = hs.chooser.new(function(choice)
            if not choice then return end
            if choice.id == "__new__" then
                self:_createTemplateFile()
            else
                self:showCommands(choice.id)
            end
        end)
        self._categoryChooser:placeholderText("Select command category")
    end

    if not self._commandChooser then
        self._commandChooser = hs.chooser.new(function(choice)
            if not choice then return end
            if choice.command and choice.command ~= "" then
                hs.eventtap.keyStrokes(choice.command)
            end
        end)
        self._commandChooser:placeholderText("Select command")
        self._commandChooser:rightClickCallback(function(row)
            if not self._lastCategory then return end
            local entries = self._categories[self._lastCategory] or {}
            local entry = entries[row]
            if entry and entry.command then
                hs.alert.show(entry.command)
            end
        end)
    end
end

--- MarkdownCommands:_refreshChoosers()
--- Method
--- Refresh chooser contents after data changes.
function obj:_refreshChoosers()
    if self._categoryChooser then
        self._categoryChooser:choices(self:_categoryChoices())
    end

    if self._commandChooser and self._lastCategory then
        self._commandChooser:choices(self:_commandChoices(self._lastCategory))
    end
end

--- MarkdownCommands:show()
--- Method
--- Show the category chooser.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:show()
    self:_loadFiles()
    self:_ensureChoosers()

    local choices = self:_categoryChoices()
    if #choices == 0 then
        hs.alert.show("No markdown command files found")
        return
    end

    self._categoryChooser:choices(choices)
    self._categoryChooser:show()
    return self
end

--- MarkdownCommands:showCommands(category)
--- Method
--- Show the command chooser for a category.
---
--- Parameters:
---  * category - A string category name.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:showCommands(category)
    self:_ensureChoosers()
    self._lastCategory = category
    local choices = self:_commandChoices(category)
    if #choices == 0 then
        hs.alert.show("No commands in " .. category)
        return
    end
    self._commandChooser:choices(choices)
    self._commandChooser:show()
    return self
end

--- MarkdownCommands:_createTemplateFile()
--- Method
--- Prompt for a new filename and write a template markdown table.
function obj:_createTemplateFile()
    if not self.watchDir then
        hs.alert.show("watchDir not set")
        return
    end

    local button, name = hs.dialog.textPrompt(
        "New command file",
        "Enter file name (without .md)",
        "",
        "Create",
        "Cancel"
    )

    if button ~= "Create" then return end
    name = trim(name or "")
    if name == "" then
        hs.alert.show("File name is required")
        return
    end

    if name:sub(-3) ~= ".md" then
        name = name .. ".md"
    end

    local path = self.watchDir .. "/" .. name
    if hs.fs.attributes(path) then
        hs.alert.show("File already exists: " .. name)
        return
    end

    local handle = io.open(path, "w")
    if not handle then
        hs.alert.show("Failed to create file")
        return
    end

    handle:write(self.templateContent)
    handle:close()
    self:_loadFiles()
    self:_refreshChoosers()
    hs.alert.show("Created " .. name)
end

--------------------------------------------------------------------------------
-- Lifecycle
--------------------------------------------------------------------------------

--- MarkdownCommands:init()
--- Method
--- Initialize internal state (no background work started).
---
--- Returns:
---  * The MarkdownCommands object.
function obj:init()
    if not self.watchDir then
        self.watchDir = hs.configdir .. "/files"
    end
    self._categories = {}
    self:_ensureChoosers()
    return self
end

--- MarkdownCommands:start()
--- Method
--- Start the directory watcher and load files.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:start()
    if not self.watchDir then
        self.watchDir = hs.configdir .. "/files"
    end

    self:_loadFiles()
    self:_ensureChoosers()

    if self._watcher then
        self._watcher:stop()
        self._watcher = nil
    end

    self._watcher = hs.pathwatcher.new(self.watchDir, function(files)
        local shouldReload = false
        for _, path in ipairs(files) do
            if path:sub(-3) == ".md" then
                shouldReload = true
                break
            end
        end

        if shouldReload then
            self:_loadFiles()
            self:_refreshChoosers()
        end
    end)

    self._watcher:start()
    return self
end

--- MarkdownCommands:setWatchDir(path)
--- Method
--- Set the directory to watch and reload files.
--- If the spoon is running, it will restart the watcher.
---
--- Parameters:
---  * path - A string path to the directory.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:setWatchDir(path)
    if not path or path == "" then return self end
    self.watchDir = path
    if self._watcher then
        self:start()
    else
        self:_loadFiles()
    end
    return self
end

--- MarkdownCommands:stop()
--- Method
--- Stop the directory watcher if running.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:stop()
    if self._watcher then
        self._watcher:stop()
        self._watcher = nil
    end
    return self
end

--- MarkdownCommands:bindHotKeys(mapping)
--- Method
--- Bind hotkeys for spoon actions.
---
--- Parameters:
---  * mapping - A table of hotkey definitions.
---
--- Returns:
---  * The MarkdownCommands object.
function obj:bindHotKeys(mapping)
    if not mapping then return self end

    local spec = {
        show = hs.fnutils.partial(self.show, self),
    }

    hs.spoons.bindHotkeysToSpec(spec, mapping)

    return self
end

return obj
