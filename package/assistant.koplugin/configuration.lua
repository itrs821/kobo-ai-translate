-- Assistant 外掛設定（只啟用 Gemini）
-- 步驟：把下面 api_key 引號裡的文字，換成你在 Google AI Studio 申請的 Gemini API key，存檔即可。
-- 這個檔案只存在 Kobo 上，請不要分享或上傳。
local CONFIGURATION = {
    provider_settings = {
        gemini = {
            default = true,
            display_name = "Gemini",
            model = "gemini-flash-latest", -- 想要品質更好可改 gemini-2.5-pro（比較慢、免費額度較少）
            base_url = "https://generativelanguage.googleapis.com/v1beta/models/",
            api_key = "PASTE-YOUR-GEMINI-API-KEY-HERE",
        },
    },

    features = {
        updater_disabled = false, -- 有新版時外掛會提示更新
        update_check_url = "https://api.github.com/repos/omer-faruq/assistant.koplugin/releases/latest",
        ota_github_url = "https://codeload.github.com/omer-faruq/assistant.koplugin",
        default_folder_for_logs = nil,
        max_text_length_for_analysis = 100000,
        max_page_size_for_analysis = 250,
        max_page_context_chars = 6000,
        term_xray_context_sentences_before = 5,
        term_xray_context_sentences_after = 5,
        term_xray_max_occurrences = 40,
        term_xray_max_characters = 30000, -- 中文書建議 30000
        prompts = {
            translate = { show_on_main_popup = true }, -- 選字選單直接出現「翻譯 (AI)」
        },
        book_level_prompts = {},
    },
}

return CONFIGURATION
