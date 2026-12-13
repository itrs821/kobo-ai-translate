-- 關閉內建翻譯（Google 翻譯）的「替代翻譯」區塊
-- 做法：請求時不要求 Google 回傳替代翻譯（dt=at）
local Translator = require("ui/translator")
local dt = Translator.trans_params and Translator.trans_params.dt
if dt then
    for i = #dt, 1, -1 do
        if dt[i] == "at" then table.remove(dt, i) end
    end
end
