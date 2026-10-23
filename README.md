# 📷 ProCamera - 橫向專業相機 iOS App

專為 iPhone 設計的橫向專業手動相機 App（頂部朝左持機模式）。

## ✨ 功能特色

1. **橫向固定取景 (手機頂部朝左)**：符合雙手握持專業微單的拍攝姿勢。
2. **左側滾輪 (SHUTTER)**：
   - 支援 `AUTO` 自動快門與手動快門檔位 (`1/8000s` ~ `2s`)。
   - 滾動具有擬真刻度動畫與觸覺微震動 (Haptics)。
3. **右側滾輪 (EXP EV)**：
   - 支援 `-3.0 EV` 到 `+3.0 EV` 曝光補償調節。
   - 即時預覽畫面明暗變化。
4. **Camera Control 焦段控制**：
   - 實時顯示**等效焦距 (如 13mm, 24mm, 48mm, 77mm, 120mm)**。
   - 滑過或切換到 **iPhone 原生光學畫質焦段 (0.5x, 1x, 2x, 3x/5x)** 時，觸發強烈機械段落震動反饋。
   - 支援擬真 Camera Control 水平觸控條平滑無級微調。
5. **專業抬頭顯示 (HUD)**：即時顯示 ISO、快門速度、EV、九宮格參考線及快門簾動畫。

## 🚀 如何在你的 iPhone 上運行

1. **開啟專案**：
   - 在 MacBook 上直接雙擊開啟 `ProCamera.xcodeproj`。
2. **連接 iPhone**：
   - 用傳輸線將 iPhone 連接至 MacBook。
3. **設定簽名 (Signing)**：
   - 在 Xcode 左側選中最上方的 `ProCamera` 專案藍色圖示。
   - 點擊標籤頁 **「Signing & Capabilities」**。
   - 在 **Team** 下拉選單中，點選登入你自己的免費 Apple ID。
   - 如果 Bundle Identifier 衝突，稍微修改一下（例如 `com.yourname.ProCamera`）。
4. **安裝到手機**：
   - 在 Xcode 頂部中央設備列表，選擇你的 **iPhone**。
   - 點擊左上角的 **「▶️ (Run)」** 按鈕。
   - Xcode 即會編譯並直接將 App 安裝至你的 iPhone！
5. **初次在 iPhone 開啟**：
   - 至 iPhone「設定」➔「一般」➔「VPN 與裝置管理」➔ 點選你的開發者憑證並點「信任」。
   - 至 iPhone「設定」➔「隱私權與安全性」➔ 開啟最下方的「開發者模式」（需要重新啟動手機）。
