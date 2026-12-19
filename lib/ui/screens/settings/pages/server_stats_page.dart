import 'package:flutter/material.dart';
import '../../../../core/constants/api_constants.dart';
import '../../../../core/localization/app_strings.dart';
import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/api_error_parser.dart';
import '../../../../data/services/api_client.dart';
import '../../../../data/services/preference_media_service.dart';
import '../../../widgets/common/app_animations.dart';
import '../../../widgets/common/app_background.dart';

class ServerAndStatsPage extends StatefulWidget {
  const ServerAndStatsPage({super.key});

  @override
  State<ServerAndStatsPage> createState() => _ServerAndStatsPageState();
}

class _ServerAndStatsPageState extends State<ServerAndStatsPage> {
  final _urlCtrl = TextEditingController(text: ApiClient.instance.baseUrl);
  final PreferenceMediaService _service = PreferenceMediaService();
  Map<String, dynamic>? _stats;
  bool _loadingStats = false;
  bool? _serverReachable;
  String? _connectionMsg;
  String? _statsError;
  bool _statsAdminOnly = false;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadStats() async {
    setState(() {
      _loadingStats = true;
      _statsError = null;
      _statsAdminOnly = false;
    });
    final probe = await ApiClient.instance.testConnection();
    if (!mounted) return;
    setState(() {
      _serverReachable = probe.reachable;
      _connectionMsg = probe.message;
    });

    if (!probe.reachable) {
      setState(() {
        _stats = null;
        _loadingStats = false;
      });
      return;
    }

    try {
      final s = await _service.getDatabaseTableStats();
      if (mounted) setState(() => _stats = s);
    } catch (e) {
      if (mounted) {
        final parsed = ApiErrorParser.parse(e);
        setState(() {
          _stats = null;
          _statsAdminOnly = parsed.contains('quyền') ||
              parsed.toLowerCase().contains('forbidden');
          _statsError = parsed;
        });
      }
    } finally {
      if (mounted) setState(() => _loadingStats = false);
    }
  }

  String _connectionText(BuildContext context, String message) {
    if (!context.isEn) return message;
    const unreachablePrefix = 'Không thể kết nối tới ';
    if (message.startsWith(unreachablePrefix)) {
      return 'Could not connect to ${message.substring(unreachablePrefix.length)}';
    }
    return switch (message) {
      'Kết nối ổn định và phiên đăng nhập hợp lệ' =>
        'Connected. Your sign-in session is valid.',
      'Hệ thống đang hoạt động (chưa đăng nhập hoặc phiên hết hạn)' =>
        'Server is online. You are signed out or your session has expired.',
      'Không thể kết nối lúc này. Vui lòng thử lại.' =>
        'Could not connect right now. Please try again.',
      _ => context.errorText(message),
    };
  }

  String? _statsNote(BuildContext context) {
    if (_serverReachable == false) {
      return context.tr('Chưa kết nối được tới máy chủ Backend.',
          'Unable to connect to the backend server.');
    }
    if (_statsAdminOnly) {
      return context.tr(
        'Kết nối API thành công. Thống kê bảng CSDL chỉ hiển thị cho tài khoản Quản trị viên (Admin).',
        'API connected. Database table stats are visible to Admin accounts only.',
      );
    }
    final error = _statsError;
    return error == null ? null : context.errorText(error);
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final isEn = context.isEn;
    final tables = _stats?['tables'] as Map? ?? {};
    final tableCount = _stats?['totalTables'] ?? 0;
    final statsNote = _statsNote(context);

    return AppBackground(
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          title: Text(isEn ? 'System & Connection' : 'Hệ thống và kết nối'),
        ),
        body: ListView(
          padding: EdgeInsets.fromLTRB(
              14, 12, 14, 24 + MediaQuery.paddingOf(context).bottom),
          children: [
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.dns_outlined,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Text(
                        isEn
                            ? 'Backend API Server'
                            : 'Kết nối máy chủ Backend API',
                        style: TextStyle(
                          color: palette.textPrimary,
                          fontWeight: FontWeight.w700,
                          fontSize: 13.5,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _urlCtrl,
                    decoration: InputDecoration(
                      labelText:
                          isEn ? 'Backend API URL' : 'Địa chỉ Backend API',
                      hintText: ApiConstants.defaultBaseUrl,
                      isDense: true,
                    ),
                  ),
                  if (_connectionMsg != null) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: (_serverReachable == true
                                ? palette.success
                                : palette.danger)
                            .withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _serverReachable == true
                                ? Icons.check_circle_outline_rounded
                                : Icons.error_outline_rounded,
                            size: 16,
                            color: _serverReachable == true
                                ? palette.success
                                : palette.danger,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _connectionText(context, _connectionMsg!),
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: _serverReachable == true
                                    ? palette.success
                                    : palette.danger,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              await ApiClient.instance.resetToDefault();
                              _urlCtrl.text = ApiClient.instance.baseUrl;
                              await _loadStats();
                            },
                            child: Text(
                              isEn ? 'Default' : 'Mặc định',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: SizedBox(
                          height: 36,
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(11),
                              ),
                            ),
                            onPressed: () async {
                              final rawUrl = _urlCtrl.text.trim();
                              if (rawUrl.isEmpty) {
                                showValidationSnackBar(
                                  context,
                                  isEn
                                      ? 'Please enter the Backend API URL before saving.'
                                      : 'Vui lòng nhập địa chỉ máy chủ Backend API trước khi lưu.',
                                );
                                return;
                              }
                              if (!rawUrl.startsWith('http://') &&
                                  !rawUrl.startsWith('https://')) {
                                showValidationSnackBar(
                                  context,
                                  isEn
                                      ? 'API URL must start with http:// or https://.'
                                      : 'Địa chỉ API phải bắt đầu bằng http:// hoặc https://.',
                                );
                                return;
                              }
                              await ApiClient.instance.setBaseUrl(rawUrl);
                              _urlCtrl.text = ApiClient.instance.baseUrl;
                              await _loadStats();
                              if (context.mounted) {
                                showValidationSnackBar(
                                  context,
                                  _serverReachable == true
                                      ? (context.isEn
                                          ? 'Saved & connected to ${ApiClient.instance.baseUrl}'
                                          : 'Đã lưu & kết nối thành công tới ${ApiClient.instance.baseUrl}')
                                      : (context.isEn
                                          ? 'URL saved, but server is not reachable yet.'
                                          : 'Đã lưu URL nhưng chưa kết nối được tới máy chủ.'),
                                  isError: _serverReachable != true,
                                );
                              }
                            },
                            child: Text(
                              isEn ? 'Save & Test' : 'Lưu & Kiểm tra',
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(13),
              decoration: BoxDecoration(
                color: palette.glassSurface.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: palette.glassBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(Icons.storage_outlined,
                          size: 18, color: palette.primary),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          isEn
                              ? 'Database ($tableCount ${tableCount == 1 ? 'table' : 'tables'})'
                              : 'Cơ sở dữ liệu ($tableCount bảng)',
                          style: TextStyle(
                            color: palette.textPrimary,
                            fontWeight: FontWeight.w700,
                            fontSize: 13.5,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: IconButton(
                          padding: EdgeInsets.zero,
                          tooltip: context.tr('Làm mới thống kê', 'Refresh statistics'),
                          onPressed: _loadStats,
                          icon: Icon(Icons.refresh_rounded,
                              size: 18, color: palette.textSecondary),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  if (_loadingStats)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 14),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (statsNote != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Text(
                        statsNote,
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 12),
                      ),
                    )
                  else
                    ...tables.entries.map((e) => Padding(
                          padding: const EdgeInsets.symmetric(vertical: 5),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  e.key.toString(),
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                              Text(
                                isEn ? '${e.value} ${e.value == 1 ? 'row' : 'rows'}' : '${e.value} dòng',
                                style: TextStyle(
                                  color: palette.primary,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 12.5,
                                ),
                              ),
                            ],
                          ),
                        )),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
