# SmartTask AI — Ứng dụng Android (Flutter)

Ứng dụng quản lý công việc cá nhân & nhóm thông minh SmartTask AI trên Android (Flutter), đồng bộ dữ liệu và nghiệp vụ đầy đủ với Web App & Backend Spring Boot API.

## Cấu trúc thư mục (`lib/`)

```text
lib/
├── main.dart                                 # Điểm vào ứng dụng, cấu hình MultiProvider & Theme
├── core/                                     # Tiện ích dùng chung, hằng số, theme & nghiệp vụ lõi
│   ├── constants/
│   │   └── api_constants.dart                # Base URL, SharedPreferences keys, resolveMediaUrl
│   ├── localization/
│   │   └── app_strings.dart                  # Hỗ trợ ngôn ngữ VI / EN
│   ├── security/
│   │   └── input_security_guard.dart         # Chống SQLi, path traversal & kiểm duyệt media an toàn
│   ├── theme/
│   │   └── app_theme.dart                    # Dark/Light theme, bảng màu Emerald, AppPalette
│   └── utils/
│       ├── api_error_parser.dart             # Chuẩn hóa lỗi Dio / Spring Boot sang thông điệp tiếng Việt
│       ├── date_time_utils.dart              # Chuẩn hóa ISO-8601 có múi giờ địa phương, định dạng ngày/giờ
│       └── task_rules.dart                   # Quy tắc Eisenhower, kiểm tra giờ làm việc, trùng lịch nhóm
├── data/                                     # Tầng dữ liệu (DTO & API Services)
│   ├── models/                               # Data models đồng bộ JSON với Backend Spring Boot
│   │   ├── ai_models.dart                    # AI parse, Auto-schedule, Import schedule, Khung giờ, AI history
│   │   ├── auth_models.dart                  # AuthResponse, UserSessionItem, LoginHistoryAccount
│   │   ├── location_models.dart              # Gợi ý địa điểm gần đây & Reverse/Forward Geocode
│   │   ├── media_models.dart                 # Lịch sử ảnh nền & avatar
│   │   ├── notification_models.dart          # Thông báo hệ thống
│   │   ├── preference_models.dart            # UserPreferenceModel (giờ làm việc, AI, DND, giao diện)
│   │   ├── productivity_models.dart          # Báo cáo năng suất & thống kê
│   │   ├── share_models.dart                 # Chia sẻ lịch trình & lời mời
│   │   ├── task_models.dart                  # TaskModel, SubtaskModel, HabitLogModel
│   │   ├── team_models.dart                  # Không gian nhóm, thành viên, issue, bình luận
│   │   └── workspace_models.dart             # Không gian cá nhân & danh mục công việc
│   └── services/                             # Giao tiếp REST API qua Dio
│       ├── api_client.dart                   # Dio singleton, Bearer JWT, interceptor 401/403
│       ├── ai_service.dart                   # /ai/* và /schedule/time-slots/*
│       ├── auth_service.dart                 # /auth/*, OTP, Google Sign-In, quản lý phiên đăng nhập
│       ├── habit_service.dart                # /habits/*
│       ├── location_service.dart             # /locations/*
│       ├── notification_service.dart         # /notifications/*
│       ├── preference_media_service.dart     # /preferences, /media/*, /digest/send-now
│       ├── productivity_service.dart         # /analytics/productivity
│       ├── schedule_share_service.dart       # /schedule-shares/*
│       ├── task_service.dart                 # /tasks/* và subtasks
│       ├── team_workspace_service.dart       # /team-workspaces/*
│       └── workspace_category_service.dart   # /workspaces/* và /categories/*
├── providers/                                # Quản lý trạng thái (ChangeNotifier / Provider)
│   ├── auth_provider.dart                    # Phiên đăng nhập, hồ sơ, bảo mật, thiết bị
│   ├── notification_provider.dart            # Danh sách thông báo & polling chưa đọc
│   ├── task_provider.dart                    # Công việc, không gian, danh mục, thói quen, AI & tùy chọn
│   └── team_provider.dart                    # Không gian nhóm, thành viên & issues
└── ui/                                       # Tầng giao diện
    ├── screens/                              # Các màn hình chính theo phân hệ
    │   ├── main_shell.dart                   # Khung điều hướng chính & thanh bottom bar kính mờ
    │   ├── ai/
    │   │   └── ai_assistant_screen.dart      # Trợ lý AI (nhập tự nhiên, giọng nói, quét thời khóa biểu)
    │   ├── analytics/
    │   │   └── analytics_screen.dart         # Phân tích năng suất & thống kê thói quen
    │   ├── auth/
    │   │   └── login_screen.dart             # Đăng nhập, đăng ký OTP, quên mật khẩu, Google Sign-In
    │   ├── calendar/
    │   │   └── calendar_screen.dart          # Lịch ngày/tuần/tháng & lọc không gian
    │   ├── notifications/
    │   │   └── notifications_screen.dart     # Trung tâm thông báo
    │   ├── settings/                         # Cài đặt được tách gọn theo từng trang chức năng
    │   │   ├── settings_screen.dart          # Trang tổng quan Cài đặt (Hub)
    │   │   └── pages/
    │   │       ├── appearance_page.dart            # Giao diện Sáng/Tối, hình nền & ngôn ngữ
    │   │       ├── notification_settings_page.dart # Nhắc nhở, DND & email tổng kết sáng
    │   │       ├── profile_security_page.dart      # Hồ sơ, avatar, xác thực email, mật khẩu, phiên thiết bị
    │   │       ├── server_stats_page.dart          # Cấu hình địa chỉ Server API & thống kê
    │   │       ├── work_schedule_page.dart         # Giờ làm việc, nghỉ trưa, ngày làm & tùy chọn AI
    │   │       └── workspace_category_page.dart    # Quản lý không gian cá nhân & danh mục
    │   ├── tasks/
    │   │   ├── tasks_screen.dart             # Danh sách công việc, thói quen & tìm kiếm
    │   │   └── eisenhower_screen.dart        # Ma trận Eisenhower 4 góc phần tư
    │   └── team/
    │       └── team_workspace_screen.dart    # Quản lý không gian làm việc nhóm (Board/List/Calendar)
    └── widgets/                              # Các thành phần & hộp thoại tái sử dụng theo nhóm nghiệp vụ
        ├── ai/
        │   ├── ai_privacy_modal.dart         # Phân quyền AI theo không gian làm việc
        │   ├── auto_schedule_modal.dart      # Tự động xếp lịch AI
        │   └── khung_gio_modal.dart          # Quản lý khung giờ học/làm việc
        ├── common/
        │   ├── app_background.dart           # Nền ứng dụng động (ảnh nền/gradient theo theme)
        │   ├── glassmorphic_bottom_bar.dart  # Thanh điều hướng nổi phong cách glassmorphism
        │   └── verify_password_dialog.dart   # Xác thực mật khẩu cho công việc bị khóa riêng tư
        ├── task/
        │   ├── nearby_places_popover.dart    # Gợi ý địa điểm gần đây theo công việc & GPS
        │   ├── schedule_invitations_modal.dart # Lời mời tham gia lịch trình & mã chia sẻ
        │   ├── schedule_share_modal.dart     # Chia sẻ lịch trình cho người khác
        │   └── task_form_modal.dart          # Tạo/sửa công việc, subtask AI, địa điểm & lặp lại
        └── team/
            ├── team_issue_modal.dart         # Tạo/xem/sửa issue & bình luận nhóm
            └── team_settings_modal.dart      # Cài đặt nhóm, thành viên, link mời & chuyển quyền
```

## Cấu hình API Server

- Địa chỉ mặc định cho Android Emulator: `http://10.0.2.2:8085/api` (xem `lib/core/constants/api_constants.dart`).
- Trên máy thật, có thể đổi trực tiếp URL Backend trong màn hình **Đăng nhập** (nút cài đặt Server) hoặc **Cài đặt → Server API & Thống kê**.

## Lệnh kiểm tra & Build

```bash
# Kiểm tra tĩnh toàn bộ mã nguồn
flutter analyze

# Chạy bộ unit & widget tests
flutter test --no-pub test/independent_regressions_test.dart

# Build file APK Debug & Release Android
flutter build apk --debug --no-pub
flutter build apk --release --no-pub
```
