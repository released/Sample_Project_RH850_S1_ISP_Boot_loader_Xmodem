# Sample_Project_RH850_S1_ISP_Boot_loader_Xmodem

[繁體中文](README.zh-TW.md) | [English](README.md)

EVM R7F701684／16 MHz 的獨立 RH850／F1KM-S1 Xmodem Boot 工程。

| 項目 | 設定 |
| --- | --- |
| Boot／App | Boot 64 KiB、App 10000、metadata 10100／256 bytes、EBASE 10200、INTBP 10400／512 entries、code 11000 |
| UART／Xmodem data | RLIN31 TX P0_5、RX P0_4，115200／8-N-1 |
| 診斷 Log | RLIN30 TX P0_2／RX P0_3，115200 8-N-1，經 J14 連至板載 UART／USB |
| Flash | FCL 32 KiB App erase、256-byte page write，RAM copy／ECC-safe read guards |

- App identity 與 IRQ 由配對 App 工程設定。image_metadata_config.h 負責 MCU／Flash／format，isp_transport_config.h 負責所選 bus。
- 可直接使用 CS+／CC-RH Build／Rebuild，既有 hooks 使用 PowerShell。build.ps1 是工程根目錄的替代入口。
- Boot 使用 DefaultBuild/boot0000_FFFF.hex，App 使用以工程命名的 _update.bin，Transfer 使用以工程命名的 standalone HEX。Build report 摘要實際 linked data。
- Smart Configurator Generate Code 後，執行相同 Rebuild 或 build.ps1。Hooks 重新產生受管理的 projections，並驗證 linked metadata、全部 512 IRQ entries 與 RAM execution sections。App-only 建置保留配對 Boot。
- ENTER／END reset 等待完整 reply 成功傳送。Xmodem control-byte TX 失敗時取消 streaming，不 reset。

## 硬體連接與映像角色

- Data UART 使用 RLIN31 TX P0_5、RX P0_4，與 bridge UART 交叉連接，設定 115200、8-N-1 並共地。
- 斷開共用 CAN／LPS branches。BLDC Starter Kit V2 移除 J21 3-4 及 5-6，其 10 kOhm 下拉會影響 reset 期間的 UART pins。
- 診斷 UART0 使用 RLIN30 P0_2／P0_3，經 J14 連接，與 binary UART data 獨立。
- 完整 board switch／pin table 見 [RH850 接線](https://released.github.io/slide_boot_loader_for_RH850/serial-device.html#rh850-uart-wiring)。
- [Xmodem 操作](https://released.github.io/slide_simple_renesas_isp_tool/xmodem.html)提供 Tool 步驟，[RH850 Xmodem](https://released.github.io/slide_boot_loader_for_RH850/xmodem-device.html#upgrade-rh850-xmodem)提供配對映像設定與機制。

Boot 安裝使用 `DefaultBuild/boot0000_FFFF.hex`。App 更新使用配對 App 的 `_update.bin`，完整 App BIN 上限 960 KiB，包含 metadata、vectors、padding 與 CRC。各工程獨立建置，App-only 建置不改動 Boot。

```mermaid
flowchart TD
  accTitle: Xmodem Boot 與 App 更新
  accDescr: 完整 ENTER reply 送出後才 reset。Boot 在 App startup 前驗證 metadata、CRC128 blocks 與完整映像 CRC32。
  A[App 收到 ENTER] --> B{完整 reply 已送出？}
  B -->|否| C[取消 pending reset]
  B -->|是| D[RAM handoff 並 reset 至 Boot]
  D --> E[驗證 staged metadata 與 START]
  E --> F[檢查 CRC16 與依序的 CRC128 blocks]
  F --> G[累積 Flash pages]
  G --> H{EOT 與 image CRC32 有效？}
  H -->|否| I[留在 Boot recovery]
  H -->|是| J[完成 ACK 並 reset]
  J --> K[Boot 驗證 App 並啟動]
  K --> L[APP_READY 與 installed metadata]
```

## 工程入口

- `custom_func.c` 提供 `hardware_init()` 初始化與 `loop()` 前景服務。應用程式的初始化與前景工作放在這些 callback，保留既有通訊 service 呼叫。
- 所選的 main／startup adapter 管理入口與交接。
- 產生的周邊原始檔留在 `src/`。使用 Code Generator 或 Smart Configurator 後，保留 MTPJ 的來源檔選擇，再重建檢查映像與向量。

## 專案配置與獨立建置

此專案包含自己的來源碼、設定 header 與建置工具，不需要相鄰的 Boot、App 或 Transfer checkout 才能編譯。資料夾名稱須與 `.mtpj` 檔名相符，必要時移除 ZIP 下載附加的尾碼。可在 CS+ 執行 Rebuild，或使用以下本地 PowerShell 入口：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\build.ps1
```

| 位置 | 責任 |
| --- | --- |
| `custom_func.c` | `hardware_init()` 初始化、`loop()` 週期工作與 runtime orchestration |
| `hal/can` | 此專案使用的 CAN service、controller driver 與 adapter |
| `hal/device` | Device、clock、peripheral 與 CPU handoff APIs |
| `hal/image` | Metadata parser／profile、映像驗證與軟體 CRC |
| `hal/flash` | 所選映像需要的 Flash 存取與 geometry APIs |
| `hal/isp` | Update／Transfer protocol 與 transport APIs |
| 根目錄設定 header | 本地 MCU／Flash、handoff 與通訊契約 |
| `tools` 與根目錄 PowerShell helpers | 本地 metadata／IRQ 產生與已連結映像檢查 |
| `src` | Code Generator 或 Smart Configurator 周邊原始碼 |

- 只有目前 CS+ 專案設定註冊的原始檔會參與連結。
- 產生的 main／vector 實作不得成為第二個有效入口。
- 程式碼產生後，保留 `custom_func.c` callbacks 與所選 startup adapter。

- Boot 與 App 各自持有本地契約。安裝配對映像時，MCU、Flash layout、image format、IRQ ABI、handoff 與通訊設定須相容。
- App release 在 App 專案的 `app_image_config.h` 與 `app_irq_handlers.h` 編輯。重建所選 App 後，重新產生 metadata、vectors、update BIN 與 timing BINs。
- App-only 建置不需要 Boot sources，也不改寫 Boot。選用的合併映像封裝可在 validated Boot artifacts 存在時讀取它們。

## 診斷文字輸出

工程本地 `retarget_config.h` 在編譯時選擇 formatter：

```c
#define TINY_PRINTF_FULL 1 /* 1: Full C99-format mode; 0: Current mode. */
```

- Mode 變更後須 Rebuild。Full 為預設，支援 C99 integer、string／character、pointer、`f/F/e/E/g/G/a/A`、`n`、`hh/h/l/ll/j/z/t/L`、flags、numeric／dynamic width 與 precision。
- Current 保留既有 format subset、finite rounding 與 attempted-character counts。
- 兩者均保留 streamed precision 與工程有界的 UART0 等待，ISP data 使用獨立介面。

```c
#include "retarget.h"
/* Foreground, after UART0 initialization. Use types matching each format. */
tiny_printf("counter=%lu status=0x%08lX\r\n", counter, status);
tiny_printf("voltage=%*.*f size=%zu\r\n", 12, 3, voltage, size);
```

- Full 使用固定 C locale 與 nearest／ties-to-even rounding。精確十進位轉換不呼叫 vendor `printf`。
- Double／long-double precision 依所選 CC-RH `-Xdbl_size` 設定，兩種類型須相同。多印小數位不會增加 floating-point precision。
- `%lc`／`%ls` 接受 C-locale ASCII wide characters，無法表示的字元回傳負值。一般 `%s` 複製 encoded bytes。
- `%p` 使用 hexadecimal `0x...`，null 為 `0x0`。C standard 將 pointer notation 定義為 implementation-defined。

- Full 回傳 UART 接受的字元數，format／count／encoding error 或 UART timeout 則回傳負值。這不代表 receiver／wire acknowledgement。
- `SendChar()` 在既有等待上限內回傳接受的 unsigned byte 或 -1。Current mode 忽略 hook error，保留 attempted-output count。
- Formatting 在 foreground 執行，不在 ISR 或 Flash P／E 路徑執行。

Format 範例與 mode table 見 [RH850 Log 指南](https://released.github.io/slide_boot_loader_for_RH850/app-development.html#rh850-runtime-log)。

## 角色與啟動流程

- 角色：Boot。
- [RH850／Xmodem Boot／App 流程與平台差異](https://released.github.io/slide_boot_loader_for_RH850/architecture.html#boot-flow-rh850-xmodem)。
- Transfer 使用自己的 programmer HEX，不進入 Flash 更新路徑。
- Boot 與 App 維持配對的映像及 IRQ 契約。
