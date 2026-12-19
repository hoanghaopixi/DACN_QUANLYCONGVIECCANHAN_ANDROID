# Tổng hợp các thay đổi đã thực hiện — SmartTask Android

> **Thời gian thực hiện:** 08/12/2026 22:38 → 09/12/2026 05:52  
> **Dự án:** `smarttask_android` (Flutter + Android Native Widgets)  
> **Trạng thái kiểm chứng cuối cùng:**
> - `flutter analyze --no-fatal-infos`: **0 errors, 0 warnings**
> - `flutter test`: **62/62 tests passed**
> - `flutter build apk --release`: Thành công (`build/app/outputs/flutter-apk/app-release.apk`, ~61.9 MB)
> - **Triển khai & chạy thử:** Đã cài đặt + bật `adb reverse tcp:8085 tcp:8085` trên cả **Vivo V2453A** (Android 15) và **Android Emulator (`emulator-5554`)**.

---

## 1. Kết nối Backend máy tính với điện thoại thật (`adb reverse`)
- Cập nhật `lib/data/services/api_client.dart`:
  - Bỏ cơ chế ép cứng `localhost` / `127.0.0.1` sang `10.0.2.2`.
  - Bổ sung `_isLocalhostReverseAvailable()` trong `ApiClient.init()`: tự động ưu tiên `http://127.0.0.1:8085/api` khi phát hiện cổng `8085` được chuyển tiếp qua `adb reverse` trên điện thoại thật, và tự lùi về `http://10.0.2.2:8085/api` trên Emulator khi không bật `adb reverse`.

---

## 2. Màn hình Lịch của tôi (`CalendarScreen`)
**File chính:** `lib/ui/screens/calendar/calendar_screen.dart`

- **Thiết kế lại bố cục chính & Top Bar:**
  - Nút 3 gạch (`Icons.menu_rounded`, không nền hộp) bên trái, thanh tìm kiếm bo tròn hết mức tích hợp `BrandFavicon` ở giữa, chuông thông báo không nền hộp bên phải.
  - Bỏ mục "Công việc sắp tới" để giao diện lịch thoáng và tập trung vào khung chọn ngày + chế độ `Ngày | Tuần | Tháng`.
- **Panel công cụ trượt từ bên trái (`_openCalendarToolsPanel`):**
  - Đưa toàn bộ bộ lọc **Trạng thái** và **Phân loại** vào trong panel.
  - Bỏ lựa chọn **"Tất cả không gian"** để tránh xung đột dữ liệu; tích hợp `WorkspaceSelectorBar` dạng floating-label ngay dưới thanh chuyển `Cá nhân | Đội nhóm`.
  - Đưa dải công cụ cuộn ngang có hiệu ứng fade mép, đặt nút **Hiện/Ẩn lịch khóa** lên đầu.
- **Tìm kiếm công việc realtime dạng nổi (Overlay):**
  - Khi gõ từ khóa, bảng **Công việc liên quan** hiển thị nổi phủ bên trên (không đẩy thanh chọn ngày xuống), chạm vào mục để nhảy tới ngày hoặc mở chi tiết.
- **Lưới lịch ngày giãn 15 phút & thanh thời gian thực:**
  - Giãn lịch ngày theo từng bước **15 phút** (`00:00` → **`23:59`**, `40dp` / 15 phút), vẽ bằng `_DayTimelineGridPainter` trong `RepaintBoundary` để cuộn mượt; hỗ trợ chạm & kéo-thả bắt dính theo khung 15 phút.
  - Thanh chỉ báo màu đỏ tự động di chuyển đúng theo thời gian hiện tại.
- **Thiết kế lại thẻ công việc trên Lịch:**
  - Hàng đầu gồm icon kéo (`drag_indicator`), khung giờ (`HH:mm - HH:mm`), icon mắt khóa gạch chéo bên trái; nút **tick tròn viền xanh** và nút menu `⋮` căn thẳng hàng ở góc trên bên phải.
  - Hiển thị tiêu đề, ghi chú kèm icon `≡`, địa điểm, tiến độ việc con / chuỗi lặp khi thẻ đủ chiều cao.
  - Bỏ tự động mở modal Chỉnh sửa ngay sau khi xác thực mật khẩu để **"Hiện lịch"** (đồng bộ trên cả Lịch, Công việc và Ma trận ưu tiên).

---

## 3. Công việc, Form Công việc, Nhân bản & Ma trận ưu tiên
**File chính:** `lib/ui/screens/tasks/tasks_screen.dart`, `lib/ui/screens/tasks/eisenhower_screen.dart`, `lib/ui/widgets/task/task_form_modal.dart`, `lib/ui/widgets/task/duplicate_schedule_modal.dart`, `lib/core/utils/task_rules.dart`, `lib/data/models/task_models.dart`, `lib/data/services/task_service.dart`

- **Thiết kế lại màn hình Công việc (`tasks_screen.dart`):**
  - Top Bar 1 hàng gọn: icon Không gian làm việc (`Icons.workspaces_outlined`) bên trái mở trực tiếp bảng chọn không gian, thanh tìm kiếm bo tròn ở giữa, chuông thông báo bên phải.
  - 5 thẻ lọc trạng thái KPI nằm gọn trên 1 hàng ngang; bỏ nút **Đặt lại** bộ lọc.
  - Thiết kế lại thẻ công việc (`_taskCard`): nút **tick hoàn thành hình tròn viền xanh** bên trái, cột nội dung ở giữa, cột icon thùng rác + `⋮` bên phải — tất cả căn giữa đồng đều theo trục dọc.
  - Cải thiện chuyển cảnh lọc mượt mà bằng widget `SmoothFilterListTransition` (chuẩn Material 3 Fade-Through).
- **Thiết kế lại Form Thêm / Chỉnh sửa công việc (`task_form_modal.dart`):**
  - Bố cục compact với hàng `Ngày | Từ | Đến` floating-label, dùng chung `WorkspaceSelectorBar`, chip phân loại cuộn ngang, cặp `Độ ưu tiên | Trạng thái` và `Ma trận Eisenhower`.
  - **Hiển thị Địa điểm thông minh (`shouldShowTaskLocationField`):** ẩn trường Địa điểm với hoạt động cá nhân (*ăn uống, học, chạy bộ, đọc sách...*) và tự động hiện khi nhập hành động có đi lại / mua sắm / gặp gỡ hoặc khi công việc đã có địa điểm sẵn.
- **Sửa triệt để lỗi Việc con (Subtasks):**
  - Bổ sung `SubtaskModel.isPersisted` (`id != null && id! > 0`) và `toCreateJson()` để không gửi nhầm ID âm tạm từ AI lên API; xử lý lỗi trực tiếp, không ghi đè mất subtask cũ khi dùng *AI Chia nhỏ*, tự lưu subtask đang nhập dở (đồng bộ thêm trong `team_issue_modal.dart`).
- **Tính năng Nhân bản công việc chuẩn Web (`duplicate_schedule_modal.dart`):**
  - Tạo mới modal Nhân bản gồm 3 tab (`Theo Thứ` | `Theo tuần` | `Ngày mai`), chip phân loại, chọn nhanh `2-4-6` / `3-5-7` / `T2-T6`, chọn phạm vi tuần và tự động bỏ qua lịch trùng; gắn vào form Chỉnh sửa và menu popup trên Lịch.
- **Lọc theo khoảng ngày trong Ma trận ưu tiên (`eisenhower_screen.dart`):**
  - Bổ sung bộ lọc **Từ ngày – Đến ngày** (hỗ trợ Tiếng Việt & English), **mặc định lọc trong 1 tuần từ ngày hiện tại** (`hôm nay` → `hôm nay + 6 ngày`, xử lý chính xác cả việc kéo dài nhiều ngày qua `matchesDateRange`).
  - Kèm chọn ngày tùy ý bằng DatePicker và 2 nút chọn nhanh: **1 tuần từ hôm nay** và **Tất cả ngày**.

---

## 4. Ghi chú & Trợ lý AI
**File chính:** `lib/ui/screens/notes/notes_screen.dart`, `lib/ui/screens/ai/ai_assistant_screen.dart`, `lib/ui/widgets/ai/auto_schedule_modal.dart`, `android/app/src/main/java/com/hhpc/smarttask_android/MainActivity.java`

- **Ghi chú (`notes_screen.dart`):**
  - Đồng bộ giao diện Top Bar gọn 1 hàng (icon chọn Không gian, thanh tìm kiếm bo tròn hết mức, chuông thông báo; đã bỏ icon dẫn widget thừa cạnh thanh search), hàng 3 thẻ KPI 2 dòng (`Tất cả`, `Đã ghim`, `Riêng tư`).
  - Khắc phục lỗi bị cắt nhãn nổi *"Không gian làm việc"* trong `WorkspaceSelectorBar`.
- **Trợ lý AI (`ai_assistant_screen.dart`, `auto_schedule_modal.dart`):**
  - Khôi phục tiêu đề **Trợ lý AI** (bỏ nút chọn không gian dài bị trùng và bỏ icon lịch sử), đưa các gợi ý nhanh sang dải chip cuộn ngang gọn 1 dòng.
  - Tinh chỉnh lại prompt **Xếp lịch tự động** cho tự nhiên và sát ngữ cảnh hơn.
- **Nhập liệu giọng nói (Google Speech-to-Text):**
  - Khai báo `<queries>` cho `ACTION_RECOGNIZE_SPEECH` trong `AndroidManifest.xml`, lọc bỏ service giả trên Vivo OriginOS tại `MainActivity.java`.
  - Khi nhấn nút Micro: gọi trực tiếp trình nhập giọng nói Google nếu đã cài; nếu máy chưa có (như Vivo), hiển thị hộp thoại hướng dẫn 1 chạm mở CH Play cài *Speech Recognition & Synthesis from Google* hoặc chuyển sang dùng micro bàn phím ngay.

---

## 5. Widget Màn hình chính (Home Screen Widgets)
**File chính:**
- Android Native: `SmartNoteWidgetProvider.java`, `SmartNoteWidgetData.java`, `SmartTaskWidgetRenderer.java`, `MainActivity.java`, `AndroidManifest.xml`, `widget_notes.xml`, `widget_notes_preview.xml`, `smartnote_widget_info.xml`, `widget_shell_*.xml`, `widget_preview.xml`
- Flutter: `lib/data/services/home_widget_sync_service.dart`, `lib/providers/note_provider.dart`, `lib/ui/screens/main_shell.dart`

- **Bổ sung Widget Ghi chú hiển thị nội dung của 1 ghi chú:**
  - Đồng bộ ghi chú từ Flutter sang Android Native Widget theo thời gian thực (tự che nội dung nếu ghi chú khóa riêng tư).
  - Hiển thị trực tiếp tiêu đề và nội dung chi tiết của 1 ghi chú thay vì danh sách nhiều ghi chú; chạm để mở thẳng ghi chú hoặc bấm `+` để tạo mới.
- **Khắc phục tràn khung & lồi chữ trên Widget Công việc và Widget Ghi chú:**
  - Bọc thẻ bo tròn trong lớp nền trong suốt có inset an toàn (`paddingBottom="6dp"`, `paddingTop="3dp"`, `paddingStart/End="2dp"`) để 2 widget đặt sát nhau theo chiều dọc không chạm che nhau.
  - Bỏ margin âm của logo watermark để nằm gọn bên trong card; tính toán chính xác chiều cao và `setMaxLines` để chữ luôn cắt gọn (`...`) trong khung widget.
- **Khắc phục ghim Widget Ghi chú trên Vivo (OriginOS):**
  - Chuyển `widget_notes_preview.xml` sang layout tĩnh nhẹ với plain text IDs, đăng ký intent-filter `ACTION_REFRESH_NOTE_WIDGETS`.
  - Thêm cơ chế tự phát hiện khi OriginOS nuốt im `requestPinAppWidget`, thử fallback bước 2, và hiển thị hướng dẫn 1 chạm mở Cài đặt ứng dụng để cấp quyền *Lối tắt màn hình chính* nếu hệ thống vẫn chặn.

---

## 6. Điều hướng, Giao diện chung, Bàn phím, Thông báo & Hiệu năng
**File chính:** `lib/ui/screens/main_shell.dart`, `lib/ui/widgets/common/glassmorphic_bottom_bar.dart`, `lib/ui/widgets/common/app_animations.dart`, `lib/ui/widgets/common/eye_lock_icon.dart`, `lib/main.dart`

- **Vuốt chuyển tab & thanh điều hướng trượt mượt:**
  - Chuyển `MainShell` sang `PageView` + `_KeepAliveTab` cho phép vuốt mượt giữa 5 tab (**Lịch ↔ Công việc ↔ Trợ lý AI ↔ Ghi chú ↔ Cài đặt**) không mất trạng thái cuộn.
  - Thêm chỉ báo nền chọn trượt mượt theo ngón tay (`bottom_nav_sliding_indicator`) trên `GlassmorphicBottomBar`.
- **Tối ưu hiệu năng (giảm lag):**
  - Gỡ bỏ `BackdropFilter` chạy nặng trên từng khung hình ở các lớp phủ/nav bar/panel và chuyển sang build Release AOT.
- **Đồng bộ phong cách Android Material thuần túy:**
  - Thu gọn toàn bộ FAB thành nút dấu `+` gọn nhẹ.
  - Bỏ khung/nền hộp bọc icon button trên toàn bộ màn hình chính và Cài đặt; bo tròn 2 đầu thanh search hết mức.
  - Chuẩn hóa toàn bộ icon con mắt khóa sang Android Material Design (`Icons.visibility_off_outlined` / `Icons.visibility_outlined`) trong `EyeLockIcon`.
  - Tạo `HorizontalFadeEdge` tự động làm mờ mềm mép trái/phải cho tất cả dải cuộn ngang trong ứng dụng.
- **Khắc phục triệt để các lỗi bàn phím, font thanh điều hướng & SnackBar:**
  - Loại bỏ hiện tượng đẩy co card / nhảy FAB / UI glitch khi nâng hạ bàn phím ở Ghi chú & các tab (dùng khoảng đệm đáy liên tục từ `viewPadding` và `viewInsets`).
  - Tự động ẩn bàn phím khi nhấn `X` / đóng modal/sheet nhờ `KeyboardDismissNavigatorObserver` và `dismissKeyboard()`.
  - Sửa lỗi đổi font và gạch vàng dưới chữ trên `GlassmorphicBottomBar` bằng cách bọc root trong `Material(type: MaterialType.transparency)`.
  - Sửa bug `SnackBar` / thông báo bị che bên dưới thanh điều hướng đáy: đưa `Stack` vào trong `Scaffold.body` kết hợp `BottomNavInsetScope` và cập nhật `showValidationSnackBar` để thông báo luôn nổi phía trên nav bar.

---

## 7. Cài đặt, Đa ngôn ngữ (English), Múi giờ & Đăng nhập
**File chính:** `lib/ui/screens/settings/settings_screen.dart`, `lib/ui/screens/settings/pages/*.dart`, `lib/core/localization/app_strings.dart`, `lib/core/utils/date_time_utils.dart`, `lib/ui/widgets/common/brand_logo.dart`, `lib/ui/screens/auth/login_screen.dart`

- **Làm gọn Cài đặt & các trang con:**
  - Bỏ nền hộp icon và phóng to icon chức năng ở `settings_screen.dart`.
  - Sắp xếp lại các trang con (`appearance_page.dart`, `profile_security_page.dart`, `server_stats_page.dart`, `work_schedule_page.dart`, `notification_settings_page.dart`, `workspace_category_page.dart`) thành các nhóm thẻ compact, hợp lý.
- **Hoàn thiện dịch Tiếng Anh toàn ứng dụng:**
  - Thêm `AppLocaleScope` gắn ở `main.dart`, cập nhật định dạng ngày giờ đa ngôn ngữ trong `date_time_utils.dart` và dịch toàn bộ màn hình chính, trang con Cài đặt, cùng toàn bộ modal/dialog khi chuyển sang chế độ **English**.
- **Mở rộng 56 múi giờ chuẩn IANA toàn cầu:**
  - Mở rộng `kTimezoneOptions` từ `UTC-12:00` đến `UTC+14:00` (bao gồm các múi giờ lệch 30/45 phút như Ấn Độ, Nepal, Myanmar, Adelaide, Chatham...) kèm bottom sheet tìm kiếm nhanh theo thành phố / quốc gia / GMT trong `work_schedule_page.dart`.
- **Cập nhật icon đăng nhập với Google (`brand_logo.dart`, `login_screen.dart`):**
  - Thay `CustomPaint` trong `GoogleMarkIcon` bằng `Image.asset('assets/brand/google.png')` dùng cho nút "Tiếp tục với Google" và badge tài khoản Google đã lưu.

---

## 8. Nghiên cứu khả năng Đăng nhập bằng vân tay (Biometric Login)
> *Mục này đã hoàn tất nghiên cứu kỹ thuật và đề xuất phương án, chưa chỉnh sửa Backend/CSDL do Backend nằm ngoài workspace `smarttask_android`.*

- **Khả thi 100% trên Android 6.0+ (tối ưu với `BiometricPrompt` trên Vivo Android 15).** Không lưu dữ liệu vân tay thô vào CSDL; chỉ lưu trạng thái chấp nhận hoặc khóa xác thực công khai của thiết bị.
- **Phía Flutter Android:** thêm `local_auth` + `flutter_secure_storage`, đổi `MainActivity` sang `FlutterFragmentActivity`, khai báo quyền `USE_BIOMETRIC`, thêm công tắc bật trong `profile_security_page.dart` và nút vân tay ở `login_screen.dart`.
- **2 phương án CSDL & Backend đề xuất:**
  1. **Phương án 1 (Nhanh & gọn):** Thêm cột `biometric_enabled BOOLEAN NOT NULL DEFAULT FALSE` (và tùy chọn `biometric_enabled_at`) vào bảng `users`/`user_preferences`; lưu token mã hóa bằng Android Keystore và kiểm tra cờ trên server khi đăng nhập.
  2. **Phương án 2 (Chuẩn bảo mật cao / Passkey):** Tạo bảng `user_biometric_credentials (id, user_id, device_id, device_name, public_key_pem, enabled, created_at, last_used_at)`, sinh cặp khóa ECDSA trong Android Keystore và xác thực bằng cơ chế challenge–verify chữ ký số.
