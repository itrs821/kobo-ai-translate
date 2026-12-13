# Kobo AI 翻譯

目前版本：**v1.0.0**（[更新紀錄](CHANGELOG.md)）。下載穩定版請到 [Releases](https://github.com/itrs821/kobo-ai-translate/releases)。

在 Kobo 原本閱讀器的選字選單加一個「**AI 翻譯**」：長按選取文字，用 Google Gemini 翻成繁體中文（台灣用語），結果直接顯示在對話框。商店買的書（有 DRM）也能用。

- Windows 一鍵安裝，不用懂程式
- 首頁維持原廠樣子，不多任何按鈕
- 已在 Kobo Forma 實測；其他使用 Kobo 原廠系統的機型（Clara、Libra、Sage、Elipsa…）應該也能用

## 需要準備

- Kobo 閱讀器（完成開機設定、系統更新到最新）＋能傳資料的 USB 線
- Windows 電腦（要能上網）
- Gemini API key：到 [Google AI Studio](https://aistudio.google.com/) 登入 Google 帳號，點「Get API key」免費取得

## 安裝

1. 到 [Releases](https://github.com/itrs821/kobo-ai-translate/releases) 下載最新版的 **Source code (zip)**，解壓縮。
2. Kobo 用 USB 接上電腦，在 Kobo 上點「**連接**」。
3. 雙擊 **`install.bat`**。第一次會自動下載 NickelMenu 與 KOReader（約 40 MB），等出現「安裝完成」。
4. 畫面要求時貼上你的 Gemini API key（在視窗按**滑鼠右鍵**貼上，畫面不會顯示），安裝程式會先測試 key 能不能用，再寫進 Kobo。
   想之後再填也可以直接按 Enter，照畫面提示手動編輯 `configuration.lua`。
5. 安全移除 Kobo、拔掉 USB。Kobo 會自動安裝並重開機，完成後**再手動重開一次**。
6. 打開任何一本書，長按選取文字 →「**AI 翻譯**」。

安裝程式開頭會顯示版本；Kobo 上的 `.adds/ai-translate/VERSION` 記錄目前裝的版本。

可以重複執行：已安裝的部分會略過，已填好的 API key 不會被覆蓋。

**更換 API key**：再執行一次 `install.bat`。它會先測試目前的 key 還能不能用，再問要不要更換；貼上新的 key 就會測試並寫入，直接按 Enter 則保留原本的。

## 使用提醒

- 需要 Wi-Fi；沒連的話會先在背景連線，等幾秒再點一次。
- 一次選一兩句最穩，太長可能在 10 秒內翻不完。
- 出現「忙線中」或「額度用完」是 Gemini 免費版的限制，稍後再試即可。
- 翻譯失敗時，Kobo 上的 `.adds/ai-translate/last.log` 會記錄原因（不含 API key）。

## 運作方式

| 元件 | 用途 |
|---|---|
| [NickelMenu](https://github.com/pgaskin/NickelMenu)（自動下載） | 在選字選單加入「AI 翻譯」 |
| [KOReader](https://github.com/koreader/koreader)（自動下載） | 借用它的 luajit 與 HTTPS 元件當翻譯引擎，不顯示入口 |
| [Assistant](https://github.com/omer-faruq/assistant.koplugin) 外掛 `package/assistant.koplugin/` | 存放 Gemini API key 的設定檔 |
| `package/ai-translate/` | 呼叫 Gemini 的程式：先用 `gemini-flash-lite-latest`，忙線時改用設定檔裡的模型；整個流程控制在 10 秒內。對話框上方顯示原文，遇到俚語或特殊語氣會加「註：」簡短說明 |
| `package/nm/ai-reader` | NickelMenu 設定：加「AI 翻譯」、隱藏底部按鈕 |
| `package/patches/` | KOReader 精簡介面（只在恢復底部按鈕、改用 KOReader 時才有作用） |

安裝程式也會在 `Kobo eReader.conf` 加入 `ExcludeSyncFolders`，避免 KOReader 的檔案被當成書顯示在首頁（原設定備份為 `.bak`）。

## 進階：恢復底部「AI Reader」按鈕（KOReader）

編輯 Kobo 上的 `.adds/nm/ai-reader`，照檔案裡的說明改 3 行，存檔後重開機。

## 致謝

提示詞格式與「同時顯示原文」參考了 [Kobo 串接 Gemini 翻譯教學](https://shigi.vercel.app/kobo-gemini)（Cloudflare Workers 做法）。

## 授權

- 本專案的程式（`install.*`、`package/ai-translate/`、`package/nm/`、`package/patches/`）：MIT，見 [LICENSE](LICENSE)
- `package/assistant.koplugin/`：GPL-3.0，版權屬原作者，見其 [LICENSE](package/assistant.koplugin/LICENSE)
- NickelMenu、KOReader 於安裝時從官方 GitHub 下載，依其各自授權
