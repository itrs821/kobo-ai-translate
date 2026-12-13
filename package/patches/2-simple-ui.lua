-- KOReader 精簡版介面
--   選字選單：只留「畫線」「新增筆記」「翻譯 (AI)」
--   上方選單：只留目錄 / 書籤與筆記 / 跳頁、字型、亮度 / Wi-Fi / 語言、檔案瀏覽、歷史 / USB / 離開
--   長按單一個字：也跳出上面的選字選單（不再跳字典）
-- 想恢復原本完整的 KOReader：刪掉這個檔案，再重新開啟 KOReader。

local logger = require("logger")
local MenuSorter = require("ui/menusorter")
local ReaderHighlight = require("apps/reader/modules/readerhighlight")
local ReaderMenu = require("apps/reader/modules/readermenu")
local FileManagerMenu = require("apps/filemanager/filemanagermenu")

---------------------------------------------------------------------------
-- 1. 上方選單：分頁與項目白名單（不在名單內的都隱藏）
---------------------------------------------------------------------------
local KEEP_MENU = {
    reader = {
        { "navi",        { "table_of_contents", "bookmarks", "go_to" } },
        { "typeset",     { "change_font" } },
        { "setting",     { "frontlight", "network", "language" } },
        { "filemanager" }, -- 回到檔案瀏覽（整個保留）
        { "main",        { "history", "mass_storage_actions", "exit_menu" } },
    },
    filemanager = {
        { "setting",     { "frontlight", "network", "language" } },
        { "main",        { "history", "mass_storage_actions", "exit_menu" } },
    },
}

local function filterTab(tab, keep_ids)
    if not keep_ids then return tab end
    local allow = {}
    for _, id in ipairs(keep_ids) do allow[id] = true end
    local out = {}
    for k, v in pairs(tab) do
        if type(k) ~= "number" then out[k] = v end -- 保留 icon、id 等屬性
    end
    for _, item in ipairs(tab) do
        if type(item) == "table" and item.id and allow[item.id] then
            table.insert(out, item)
        end
    end
    return out
end

local orig_mergeAndSort = MenuSorter.mergeAndSort
MenuSorter.mergeAndSort = function(self, config_prefix, item_table, order)
    local tabs = orig_mergeAndSort(self, config_prefix, item_table, order)
    local spec = KEEP_MENU[config_prefix]
    if not spec or type(tabs) ~= "table" then return tabs end
    local ok, result = pcall(function()
        local by_id = {}
        for _, t in ipairs(tabs) do
            if type(t) == "table" and t.id then by_id[t.id] = t end
        end
        local out = {}
        for _, s in ipairs(spec) do
            local t = by_id[s[1]]
            if t then
                local ft = filterTab(t, s[2])
                if #ft > 0 or ft.callback then table.insert(out, ft) end
            end
        end
        return out
    end)
    if ok and type(result) == "table" and #result > 0 then
        return result
    end
    logger.warn("simple-ui: menu filter skipped", result)
    return tabs -- 出問題時退回完整選單，不會讓 KOReader 壞掉
end

-- 分頁變少了，記住的「上次分頁」可能超出範圍，這裡把它拉回第一頁
local function clampTab(menu, tab_index, setting_key)
    if menu.tab_item_table == nil and menu.setUpdateItemTable then
        menu:setUpdateItemTable()
    end
    local n = menu.tab_item_table and #menu.tab_item_table or 0
    if n == 0 then return tab_index end
    if tab_index and (tab_index < 1 or tab_index > n) then tab_index = 1 end
    if menu.last_tab_index and (menu.last_tab_index < 1 or menu.last_tab_index > n) then
        menu.last_tab_index = 1
    end
    if setting_key then
        local saved = G_reader_settings:readSetting(setting_key)
        if saved and (saved < 1 or saved > n) then
            G_reader_settings:saveSetting(setting_key, 1)
        end
    end
    return tab_index
end

local orig_reader_show = ReaderMenu.onShowMenu
ReaderMenu.onShowMenu = function(self, tab_index, ...)
    tab_index = clampTab(self, tab_index)
    return orig_reader_show(self, tab_index, ...)
end

local orig_fm_show = FileManagerMenu.onShowMenu
FileManagerMenu.onShowMenu = function(self, tab_index, ...)
    tab_index = clampTab(self, tab_index, "filemanagermenu_tab_index")
    return orig_fm_show(self, tab_index, ...)
end

---------------------------------------------------------------------------
-- 2. 選字選單：只留 畫線 / 新增筆記 / 翻譯 (AI)
---------------------------------------------------------------------------
local function keepButton(idx)
    return idx == "02_highlight"
        or idx == "04_add_note"
        or (type(idx) == "string" and idx:match("^assistant_%d+_translate$") ~= nil)
end

local orig_showHighlightMenu = ReaderHighlight.onShowHighlightMenu
ReaderHighlight.onShowHighlightMenu = function(self, index)
    local all = self._highlight_buttons
    if type(all) ~= "table" then
        return orig_showHighlightMenu(self, index)
    end
    local kept, has_ai_translate = {}, false
    for k, v in pairs(all) do
        if keepButton(k) then
            kept[k] = v
            if k:match("^assistant_") then has_ai_translate = true end
        end
    end
    -- 萬一 AI 翻譯按鈕沒出現（例如外掛還沒設定好），至少留 AI Assistant 入口
    if not has_ai_translate and all.ai_assistant then
        kept.ai_assistant = all.ai_assistant
    end
    self._highlight_buttons = kept
    local ok, res = pcall(orig_showHighlightMenu, self, index)
    self._highlight_buttons = all
    if not ok then error(res) end
    return res
end

---------------------------------------------------------------------------
-- 3. 長按單一個字也跳出選字選單，不跳字典
---------------------------------------------------------------------------
G_reader_settings:makeTrue("highlight_action_on_single_word")
