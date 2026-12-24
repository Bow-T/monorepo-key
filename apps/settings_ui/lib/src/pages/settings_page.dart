// settings_page.dart
// ------------------
// Màn hình cài đặt chính của Bow Go, kiểu Guildhall (xem app_theme.dart).
// Bố cục dual-pane: Sidebar bên trái, nội dung cài đặt cuộn bên phải.
// Tự động lưu cấu hình xuống file JSON để bộ gõ Swift đồng bộ.

import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import 'package:iconsax_flutter/iconsax_flutter.dart';
import 'package:flutter/services.dart';
import 'package:viet_engine/viet_engine.dart' hide InputMethod, ToneStyle;

import '../models/settings.dart';
import '../services/permission_status_service.dart';
import '../services/stats_service.dart';
import '../services/preview_engine.dart';
import '../services/settings_service.dart';
import '../services/update_service.dart';
import '../theme/app_theme.dart';
import '../widgets/hotkey_recorder.dart';
import '../widgets/pixel.dart';
import '../widgets/pixel_controls.dart';

/// Các tab chức năng trong menu cài đặt.
enum SettingsTab { general, shortcuts, clipboard, screenshot, macros, autocorrect, convert, stats, troubleshoot, update, about }

/// Các phép biến đổi cho công cụ chuyển mã.
enum _Op { none, removeDiacritics, upper, lower, capWords, capFirst }

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.onToggleTheme});

  /// Đổi sáng/tối (nút ở header).
  final VoidCallback onToggleTheme;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final _service = SettingsService.instance;
  final _permStatus = PermissionStatusService.instance;
  final _stats = StatsService.instance;
  final _testController = TextEditingController();
  String _preview = '';

  // Ô tìm kiếm trong tab Tự sửa lỗi (lọc theo cả "sai" và "đúng").
  final _autoCorrectSearch = TextEditingController();

  // Tab hiện tại đang chọn
  SettingsTab _activeTab = SettingsTab.general;

  // Trạng thái kiểm tra cập nhật (Tab Cập nhật).
  UpdateResult _update = UpdateResult.idle;
  // Tăng mỗi lần kiểm tra để card kết quả luôn fade-in lại (kể cả trùng trạng thái).
  int _updateCheckSeq = 0;

  // Trạng thái cho công cụ chuyển mã (Tab Chuyển mã)
  final _input = TextEditingController();
  CodeTable _from = CodeTable.unicode;
  CodeTable _to = CodeTable.unicode;
  _Op _op = _Op.none;

  BowSettings get s => _service.value;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onSettings);
    _permStatus.addListener(_onPermStatus);
    _stats.addListener(_onStats);
    _testController.addListener(_recomputePreview);
    _input.addListener(() => setState(() {}));
    _autoCorrectSearch.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _service.removeListener(_onSettings);
    _permStatus.removeListener(_onPermStatus);
    _stats.removeListener(_onStats);
    _testController.dispose();
    _input.dispose();
    _autoCorrectSearch.dispose();
    super.dispose();
  }

  void _onPermStatus() {
    if (mounted) setState(() {});
  }

  void _onStats() {
    if (mounted) setState(() {});
  }

  void _onSettings() {
    if (mounted) {
      setState(_recomputePreview);
    }
  }

  void _recomputePreview() {
    final engine = PreviewEngine(method: s.method, toneStyle: s.toneStyle);
    setState(() => _preview = engine.transform(_testController.text));
  }

  void _save(BowSettings next) => _service.update(next);

  /// Lưu phím tắt `hk` của `feature`, trừ khi tổ hợp đã thuộc tính năng khác —
  /// bộ gõ chỉ chạy được MỘT trong hai, nên chặn và báo thay vì lưu.
  void _saveHotkey(String feature, Hotkey hk, BowSettings next) {
    final owner = hotkeyConflict(s, feature, hk);
    if (owner != null) {
      _showSnack('${hk.display} đã dùng cho $owner. Chọn tổ hợp khác.', error: true);
      return;
    }
    _save(next);
  }

  /// Tính kết quả của công cụ chuyển mã.
  String get _convertOutput {
    var text = _input.text;
    if (text.isEmpty) return '';
    if (_from != _to) {
      text = TextConverter.convert(text, from: _from, to: _to);
    }
    switch (_op) {
      case _Op.none:
        break;
      case _Op.removeDiacritics:
        text = TextConverter.removeDiacritics(text);
      case _Op.upper:
        text = TextConverter.changeCase(text, LetterCase.allUpper);
      case _Op.lower:
        text = TextConverter.changeCase(text, LetterCase.allLower);
      case _Op.capWords:
        text = TextConverter.changeCase(text, LetterCase.capitalizeWords);
      case _Op.capFirst:
        text = TextConverter.changeCase(text, LetterCase.capitalizeFirst);
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final ready = s.enabled;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1000),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(context, ready),
                  const SizedBox(height: AppSpacing.md),
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildSidebar(context),
                        const SizedBox(width: AppSpacing.md),
                        Expanded(child: _buildContentPane(context)),
                      ],
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  _footer(context),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context, bool ready) {
    return Row(
      children: [
        const _AppBadge(),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Bow Go', style: Theme.of(context).textTheme.titleLarge),
              Text('Cài đặt bộ gõ', style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
        PixelStatusToggle(
          ready: ready,
          onToggleTheme: widget.onToggleTheme,
        ),
      ],
    );
  }

  // ── Sidebar Navigation ──────────────────────────────────────────────────

  Widget _buildSidebar(BuildContext context) {
    // Cuộn được để trên cửa sổ thấp vẫn với tới các tab cuối (Cập nhật/Thông tin).
    // Padding phải chừa chỗ cho hiệu ứng dịch-phải khi hover/chọn tab.
    return SizedBox(
      width: 175,
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(right: 2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildSidebarTab(SettingsTab.general, Iconsax.setting_2, 'Bộ gõ'),
            _buildSidebarTab(SettingsTab.shortcuts, Iconsax.flash, 'Phím tắt'),
            _buildSidebarTab(SettingsTab.clipboard, Iconsax.clipboard_text, 'Clipboard'),
            _buildSidebarTab(SettingsTab.screenshot, Iconsax.camera, 'Chụp hình'),
            _buildSidebarTab(SettingsTab.macros, Iconsax.document_text, 'Gõ tắt'),
            _buildSidebarTab(SettingsTab.autocorrect, Iconsax.magicpen, 'Tự sửa lỗi'),
            _buildSidebarTab(SettingsTab.convert, Iconsax.arrow_swap_horizontal, 'Chuyển mã'),
            _buildSidebarTab(SettingsTab.stats, Iconsax.chart_2, 'Thống kê'),
            _buildSidebarTab(SettingsTab.troubleshoot, Iconsax.setting_2, 'Sửa lỗi'),
            _buildSidebarTab(SettingsTab.update, Iconsax.cloud_change, 'Cập nhật'),
            _buildSidebarTab(SettingsTab.about, Iconsax.info_circle, 'Thông tin'),
          ],
        ),
      ),
    );
  }

  Widget _buildSidebarTab(SettingsTab tab, IconData icon, String label) {
    final selected = _activeTab == tab;
    final t = context.tokens;

    return PixelHover(
      onTap: () => setState(() => _activeTab = tab),
      builder: (hovering) {
        return Container(
          margin: const EdgeInsets.only(bottom: 2),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: surface(selected
              ? t.selected
              : (hovering ? t.inset : t.inset.withAlpha(0))),
          child: Row(
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? t.accentText : t.textSecondary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                    fontSize: 13,
                    color: selected || hovering
                        ? t.textPrimary
                        : t.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ── Content Area & Tabs ─────────────────────────────────────────────────

  Widget _buildContentPane(BuildContext context) {
    return PixelPanel(
      radius: AppRadii.panel,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadii.panel),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              switch (_activeTab) {
                SettingsTab.general => _buildGeneralTab(context),
                SettingsTab.shortcuts => _buildShortcutsTab(context),
                SettingsTab.clipboard => _buildClipboardTab(context),
                SettingsTab.screenshot => _buildScreenshotTab(context),
                SettingsTab.macros => _buildMacrosTab(context),
                SettingsTab.autocorrect => _buildAutoCorrectTab(context),
                SettingsTab.convert => _buildConvertTab(context),
                SettingsTab.stats => _buildStatsTab(context),
                SettingsTab.troubleshoot => _buildTroubleshootTab(context),
                SettingsTab.update => _buildUpdateTab(context),
                SettingsTab.about => _buildAboutTab(context),
              }
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabSectionTitle(String text) {
    final t = context.tokens;
    return Text(
      text,
      style: TextStyle(
        fontWeight: FontWeight.w600,
        fontSize: 12,
        color: t.textSecondary,
      ),
    );
  }

  Widget _tabDivider() {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Container(
        height: 1,
        color: t.outline,
      ),
    );
  }

  Widget _buildPixelInfoCard(BuildContext context, String title, String content) {
    final t = context.tokens;
    return PixelPanel(
      padding: const EdgeInsets.all(12),
      fill: t.inset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Iconsax.info_circle, color: t.warning, size: 14),
              const SizedBox(width: 8),
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 11,
                  color: t.warning,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            content,
            style: TextStyle(
              fontSize: 13,
              color: t.textSecondary,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // ── Tab 1: Bộ gõ ────────────────────────────────────────────────────────

  Widget _buildGeneralTab(BuildContext context) {
    final ready = s.enabled;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Trạng thái bộ gõ'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Kích hoạt bộ gõ',
          subtitle: ready ? 'Đang bật gõ tiếng Việt' : 'Đang gõ tiếng Anh thô',
          control: PixelSwitch(
            value: s.enabled,
            onChanged: (v) => _save(s.copyWith(enabled: v)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Phương thức gõ'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Kiểu gõ',
          subtitle: s.method == InputMethod.telex
              ? 'aa→â, w→ư, s/f/r/x/j → dấu'
              : '6→mũ, 7→móc, 8→trăng, 1-5 → dấu',
          control: PixelSegmented<InputMethod>(
            value: s.method,
            options: const [
              (InputMethod.telex, 'Telex'),
              (InputMethod.vni, 'VNI'),
            ],
            onChanged: (v) => _save(s.copyWith(method: v)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Đặt dấu thanh'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Chính tả',
          subtitle: s.toneStyle.example,
          control: PixelSegmented<ToneStyle>(
            value: s.toneStyle,
            options: const [
              (ToneStyle.modern, 'Hiện đại'),
              (ToneStyle.old, 'Kiểu cũ'),
            ],
            onChanged: (v) => _save(s.copyWith(toneStyle: v)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Tính năng thông minh'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Khởi động cùng hệ thống',
          subtitle: s.launchAtLogin
              ? 'Bộ gõ tự chạy khi đăng nhập máy'
              : 'Bật để bộ gõ tự chạy khi mở máy',
          control: PixelSwitch(
            value: s.launchAtLogin,
            onChanged: (v) => _save(s.copyWith(launchAtLogin: v)),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SettingRow(
          title: 'Smart Switch',
          subtitle: s.smartSwitch
              ? 'Tự nhớ bật/tắt cho mỗi app (${s.perApp.length} app)'
              : 'Tự nhớ trạng thái theo từng app',
          control: PixelSwitch(
            value: s.smartSwitch,
            onChanged: (v) => _save(s.copyWith(smartSwitch: v)),
          ),
        ),
        const SizedBox(height: AppSpacing.md),
        SettingRow(
          title: 'Tự khôi phục',
          subtitle: s.autoRestoreEnglish
              ? 'Trả phím gốc khi gõ từ tiếng Anh không hợp lệ'
              : 'Bật để gõ "terminal", "google"… không bị lỗi',
          control: PixelSwitch(
            value: s.autoRestoreEnglish,
            onChanged: (v) => _save(s.copyWith(autoRestoreEnglish: v)),
          ),
        ),
        _tabDivider(),

        _buildTestBoxInline(context),
      ],
    );
  }

  Widget _buildTestBoxInline(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _tabSectionTitle('Khu vực gõ thử'),
        const SizedBox(height: AppSpacing.sm),
        Container(
          decoration: surface(t.inset, border: t.outline),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: TextField(
            controller: _testController,
            cursorColor: t.accentText,
            cursorWidth: 2,
            style: TextStyle(
              fontSize: 14,
              color: t.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Gõ thử tiếng Việt ở đây…',
              hintStyle: TextStyle(
                  color: t.textMuted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        Container(
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 44),
          decoration: surface(AppColors.accent.withValues(alpha: 0.22), border: t.accentText),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          alignment: Alignment.centerLeft,
          child: Text(
            _preview.isEmpty ? '—' : _preview,
            style: TextStyle(
              fontSize: 14,
              color: _preview.isEmpty ? t.textMuted : t.accentText,
            ),
          ),
        ),
      ],
    );
  }

  // ── Tab 2: Phím tắt ──────────────────────────────────────────────────────

  Widget _buildShortcutsTab(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Bật/tắt bộ gõ'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Phím tắt bộ gõ',
          subtitle: 'Tổ hợp chuyển chế độ gõ (⌃⇧ mặc định)',
          control: HotkeyRecorder(
            hotkey: s.hotkey,
            allowModifierOnly: true,
            onChanged: (hk) => _saveHotkey('bật/tắt bộ gõ', hk, s.copyWith(hotkey: hk)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Lịch sử clipboard'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Phím tắt clipboard',
          subtitle: 'Mở overlay HUD lịch sử copy (^V mặc định)',
          control: HotkeyRecorder(
            hotkey: s.clipboardHistoryHotkey,
            onChanged: (hk) => _saveHotkey(
                'lịch sử clipboard', hk, s.copyWith(clipboardHistoryHotkey: hk)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Chụp màn hình'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Phím tắt chụp màn hình',
          subtitle: 'Chọn vùng màn hình để chụp (⌃⇧S mặc định)',
          control: HotkeyRecorder(
            hotkey: s.screenshotHotkey,
            onChanged: (hk) =>
                _saveHotkey('chụp màn hình', hk, s.copyWith(screenshotHotkey: hk)),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Biến đổi chữ đã chọn'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật biến đổi chữ',
          subtitle: s.textTransformEnabled
              ? 'Bôi đen chữ → phím tắt → bỏ dấu/IN HOA/chuyển mã'
              : 'Bật để biến đổi nhanh vùng chữ đã bôi đen',
          control: PixelSwitch(
            value: s.textTransformEnabled,
            onChanged: (v) => _save(s.copyWith(textTransformEnabled: v)),
          ),
        ),
        if (s.textTransformEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt biến đổi chữ',
            subtitle: 'Mở bảng chọn thao tác tại con trỏ (⌃⇧T mặc định).\nKhông sửa tại chỗ được (web, PDF, Terminal) thì kết quả được chép vào clipboard.',
            control: HotkeyRecorder(
              hotkey: s.textTransformHotkey,
              onChanged: (hk) =>
                  _saveHotkey('biến đổi chữ', hk, s.copyWith(textTransformHotkey: hk)),
            ),
          ),
        ],
        _tabDivider(),

        _tabSectionTitle('Gõ nhanh ký tự & emoji'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật bảng gõ nhanh',
          subtitle: s.symbolPickerEnabled
              ? 'Mở bảng chọn ký tự đặc biệt & emoji để chèn nhanh'
              : 'Bật để mở bảng chọn ký tự bằng phím tắt',
          control: PixelSwitch(
            value: s.symbolPickerEnabled,
            onChanged: (v) => _save(s.copyWith(symbolPickerEnabled: v)),
          ),
        ),
        if (s.symbolPickerEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt bảng ký tự',
            subtitle: 'Mở bảng ký tự tại con trỏ (⌃⇧K mặc định)',
            control: HotkeyRecorder(
              hotkey: s.symbolPickerHotkey,
              onChanged: (hk) =>
                  _saveHotkey('bảng ký tự', hk, s.copyWith(symbolPickerHotkey: hk)),
            ),
          ),
        ],
        _tabDivider(),

        _tabSectionTitle('Dán sticker (emoji ảnh)'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật bảng sticker',
          subtitle: s.stickerPickerEnabled
              ? 'Chọn emoji ảnh để dán ẢNH vào tin nhắn/ghi chú'
              : 'Bật để mở bảng dán sticker bằng phím tắt',
          control: PixelSwitch(
            value: s.stickerPickerEnabled,
            onChanged: (v) => _save(s.copyWith(stickerPickerEnabled: v)),
          ),
        ),
        if (s.stickerPickerEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt bảng sticker',
            subtitle: 'Mở bảng sticker tại con trỏ (⌃⇧J mặc định)',
            control: HotkeyRecorder(
              hotkey: s.stickerPickerHotkey,
              onChanged: (hk) =>
                  _saveHotkey('bảng sticker', hk, s.copyWith(stickerPickerHotkey: hk)),
            ),
          ),
        ],
        _tabDivider(),

        _tabSectionTitle('Đếm vùng bôi đen'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật đếm từ & ký tự',
          subtitle: s.countSelectionEnabled
              ? 'Bôi đen → phím tắt → hiện số từ, ký tự, dòng'
              : 'Bật để đếm nhanh vùng chữ đã bôi đen',
          control: PixelSwitch(
            value: s.countSelectionEnabled,
            onChanged: (v) => _save(s.copyWith(countSelectionEnabled: v)),
          ),
        ),
        if (s.countSelectionEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt đếm',
            subtitle: 'Đếm vùng đang bôi đen (⌃⇧C mặc định)',
            control: HotkeyRecorder(
              hotkey: s.countSelectionHotkey,
              onChanged: (hk) =>
                  _saveHotkey('đếm từ & ký tự', hk, s.copyWith(countSelectionHotkey: hk)),
            ),
          ),
        ],
        _tabDivider(),

        _tabSectionTitle('Trợ lý AI'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật trợ lý AI',
          subtitle: s.aiEnabled
              ? 'Bôi đen → phím tắt → dịch, tóm tắt, sửa ngữ pháp, hỏi tự do'
              : 'Cần nhập API key ở menu bar bộ gõ trước khi dùng',
          control: PixelSwitch(
            value: s.aiEnabled,
            onChanged: (v) => _save(s.copyWith(aiEnabled: v)),
          ),
        ),
        if (s.aiEnabled) ...[
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Hãng AI',
            subtitle: s.aiProvider == 'openai'
                ? 'Dùng ChatGPT (OpenAI)'
                : 'Dùng Claude (Anthropic)',
            control: PixelSegmented<String>(
              value: s.aiProvider,
              options: const [
                ('claude', 'Claude'),
                ('openai', 'ChatGPT'),
              ],
              onChanged: (v) => _save(s.copyWith(aiProvider: v)),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Model',
            subtitle: s.aiProvider == 'openai' ? s.aiOpenAIModel : s.aiClaudeModel,
            control: PixelButton(
              label: 'Sửa',
              small: true,
              expand: false,
              height: 32,
              onPressed: () => _editAIModel(context),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt AI',
            subtitle: 'Mở bảng chọn thao tác AI (⌃⇧G mặc định)',
            control: HotkeyRecorder(
              hotkey: s.aiHotkey,
              onChanged: (hk) => _saveHotkey('trợ lý AI', hk, s.copyWith(aiHotkey: hk)),
            ),
          ),
        ],
        _tabDivider(),

        _buildPixelInfoCard(
          context,
          'Trợ lý AI: API key & riêng tư',
          '• Nhập API key ở menu bar bộ gõ: biểu tượng Bow Go → Tính năng → Trợ lý AI → "Nhập API key…". Key lưu an toàn trong Keychain, không ghi vào file cài đặt.\n'
          '• Văn bản bạn bôi đen sẽ được gửi tới máy chủ của hãng AI đã chọn (Anthropic/OpenAI) để xử lý.\n'
          '• Kết quả hiện trong cửa sổ popup có nút Copy, không ghi đè văn bản gốc.',
        ),

        const SizedBox(height: AppSpacing.sm),
        _buildPixelInfoCard(
          context,
          'Lưu ý về phím tắt',
          '• Phím tắt chỉ-modifier (như Ctrl+Shift) cần nhấn đúng các phím và nhả ra để kích hoạt.\n'
          '• Phím tắt có phím chữ (như Ctrl+V) cần được giữ kết hợp cùng phím chữ.\n'
          '• Nhấn Esc hoặc click bên ngoài để đóng bảng lịch sử clipboard.',
        ),
      ],
    );
  }

  // ── Tab 3: Clipboard ────────────────────────────────────────────────────

  Widget _buildClipboardTab(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Lịch sử sao chép'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật lịch sử clipboard',
          subtitle: s.clipboardHistoryEnabled
              ? 'Lưu tạm các văn bản đã sao chép'
              : 'Bật để lưu và xem lại lịch sử copy',
          control: PixelSwitch(
            value: s.clipboardHistoryEnabled,
            onChanged: (v) => _save(s.copyWith(clipboardHistoryEnabled: v)),
          ),
        ),
        if (s.clipboardHistoryEnabled) ...[
          _tabDivider(),
          _tabSectionTitle('Giới hạn bộ nhớ'),
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Số mục tối đa',
            subtitle: 'Giới hạn tối đa (${s.clipboardHistoryLimit} mục)',
            control: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                PixelIconButton(
                  icon: Iconsax.minus,
                  iconSize: 14,
                  size: 32,
                  onPressed: s.clipboardHistoryLimit > 10
                      ? () => _save(s.copyWith(clipboardHistoryLimit: s.clipboardHistoryLimit - 10))
                      : () {},
                ),
                Container(
                  width: 48,
                  alignment: Alignment.center,
                  child: Text(
                    '${s.clipboardHistoryLimit}',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                      color: t.textPrimary,
                    ),
                  ),
                ),
                PixelIconButton(
                  icon: Iconsax.add,
                  iconSize: 14,
                  size: 32,
                  onPressed: s.clipboardHistoryLimit < 100
                      ? () => _save(s.copyWith(clipboardHistoryLimit: s.clipboardHistoryLimit + 10))
                      : () {},
                ),
              ],
            ),
          ),
        ],
        _tabDivider(),
        _buildPixelInfoCard(
          context,
          'Bảo mật an toàn',
          'Bộ gõ tự động bỏ qua các dữ liệu nhạy cảm được sao chép từ các ứng dụng quản lý mật khẩu như Keychain Access, 1Password, Bitwarden, KeePassXC... hoặc các ứng dụng đánh dấu Transient/Concealed.',
        ),
      ],
    );
  }

  // ── Tab: Chụp màn hình ──────────────────────────────────────────────────

  Widget _buildScreenshotTab(BuildContext context) {
    final st = _permStatus.value;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Chụp màn hình'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật chụp màn hình',
          subtitle: s.screenshotEnabled
              ? 'Chọn vùng, vẽ chú thích, tự copy vào clipboard'
              : 'Bật để chụp và chú thích vùng màn hình',
          control: PixelSwitch(
            value: s.screenshotEnabled,
            onChanged: (v) => _save(s.copyWith(screenshotEnabled: v)),
          ),
        ),
        if (s.screenshotEnabled) ...[
          _tabDivider(),
          _tabSectionTitle('Phím tắt'),
          const SizedBox(height: AppSpacing.sm),
          SettingRow(
            title: 'Phím tắt chụp',
            subtitle: 'Nhấn để bắt đầu chọn vùng (⌃⇧S mặc định)',
            control: HotkeyRecorder(
              hotkey: s.screenshotHotkey,
              onChanged: (hk) =>
                _saveHotkey('chụp màn hình', hk, s.copyWith(screenshotHotkey: hk)),
            ),
          ),
          _tabDivider(),
          _tabSectionTitle('Quyền ghi màn hình'),
          const SizedBox(height: AppSpacing.sm),
          if (st.known)
            _permissionRow(
              context,
              label: 'Screen Recording (Ghi màn hình)',
              sub: 'Để chụp được nội dung màn hình',
              granted: st.screenRecording,
              settingsUrl:
                  'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture',
            )
          else
            _buildPixelInfoCard(
              context,
              'Chưa rõ trạng thái quyền',
              'Hãy mở bộ gõ Bow Go ít nhất một lần để kiểm tra quyền Ghi màn hình.',
            ),
        ],
        _tabDivider(),
        _buildPixelInfoCard(
          context,
          'Cách dùng',
          '• Nhấn phím tắt rồi kéo chuột chọn vùng cần chụp.\n'
          '• Dùng thanh công cụ để vẽ: bút, mũi tên, khung, chữ.\n'
          '• Copy (hoặc Enter): copy ảnh vào clipboard — tự lưu vào lịch sử Clipboard.\n'
          '• Copy chữ: mở ảnh như Preview của macOS — trỏ vào chữ (kể cả tiếng Việt), '
          'bôi đen đoạn cần rồi ⌘C, hoặc bấm Copy hết.\n'
          '• Lưu: lưu ảnh ra file PNG. Esc: thoát.\n'
          '• Mục ảnh trong lịch sử Clipboard cũng có nút copy chữ trong ảnh.',
        ),
      ],
    );
  }

  // ── Tab 4: Gõ tắt / Macro ───────────────────────────────────────────────

  Widget _buildMacrosTab(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Cấu hình gõ tắt'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Sử dụng gõ tắt',
          subtitle: s.macroEnabled
              ? 'Gõ từ viết tắt + Space → bung từ đầy đủ'
              : 'Bật để kích hoạt tính năng gõ tắt',
          control: PixelSwitch(
            value: s.macroEnabled,
            onChanged: (v) => _save(s.copyWith(macroEnabled: v)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Gõ tắt emoji',
          subtitle: s.emojiShortcutsEnabled
              ? 'Gõ :cry: → 😢 · :fire: → 🔥 · :vn: → 🇻🇳'
              : 'Bật để gõ emoji bằng shortcode kiểu :tên:',
          control: PixelSwitch(
            value: s.emojiShortcutsEnabled,
            onChanged: (v) => _save(s.copyWith(emojiShortcutsEnabled: v)),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Hoàn tác khi bung',
          subtitle: s.undoExpansionEnabled
              ? 'Backspace ngay sau bung → về lại chữ gốc (vn ← Việt Nam)'
              : 'Bật để Backspace hoàn tác gõ tắt/emoji/tự-sửa vừa bung',
          control: PixelSwitch(
            value: s.undoExpansionEnabled,
            onChanged: (v) => _save(s.copyWith(undoExpansionEnabled: v)),
          ),
        ),
        if (s.macroEnabled) ...[
          _tabDivider(),
          Row(
            children: [
              _tabSectionTitle('Danh sách mục gõ tắt'),
              const Spacer(),
              PixelButton(
                label: 'Thêm mới',
                icon: Iconsax.add,
                color: AppColors.accent,
                small: true,
                expand: false,
                height: 32,
                onPressed: () => _editMacro(context, null),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.sm),
          if (s.macros.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 24),
              alignment: Alignment.center,
              child: Text(
                '(Chưa cấu hình từ viết tắt nào)',
                style: TextStyle(
                  fontSize: 14,
                  color: t.textMuted,
                ),
              ),
            )
          else
            ListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: s.macros.length,
              itemBuilder: (ctx, index) => _macroRow(context, index),
            ),
        ],
      ],
    );
  }

  // ── Tab: Tự sửa lỗi gõ nhanh ────────────────────────────────────────────

  Widget _buildAutoCorrectTab(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Tự sửa lỗi gõ nhanh'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Bật tự sửa lỗi',
          subtitle: s.autoCorrect
              ? 'Gõ nhanh sai dấu tự sửa khi kết thúc từ: "giừo"→"giờ"'
              : 'Bật để tự sửa lỗi đặt dấu sai khi gõ nhanh',
          control: PixelSwitch(
            value: s.autoCorrect,
            onChanged: (v) => _save(s.copyWith(autoCorrect: v)),
          ),
        ),
        if (s.autoCorrect) ...[
          _tabDivider(),
          _tabSectionTitle('Danh sách từ tự sửa'),
          const SizedBox(height: AppSpacing.sm),
          // Nhập/Xuất danh sách để mang sang máy khác (settings không tự
          // đồng bộ giữa các máy — mỗi máy có file riêng). Dùng Wrap để cụm
          // nút tự xuống dòng khi cửa sổ hẹp, tránh tràn ngang.
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 8,
            children: [
              PixelButton(
                label: 'Nhập',
                icon: Iconsax.import_1,
                small: true,
                expand: false,
                height: 32,
                onPressed: () => _importAutoCorrectPairs(context),
              ),
              PixelButton(
                label: 'Xuất',
                icon: Iconsax.export_1,
                small: true,
                expand: false,
                height: 32,
                onPressed: s.autoCorrectPairs.isEmpty
                    ? null
                    : () => _exportAutoCorrectPairs(context),
              ),
              PixelButton(
                label: 'Thêm mới',
                icon: Iconsax.add,
                color: AppColors.accent,
                small: true,
                expand: false,
                height: 32,
                onPressed: () => _editAutoCorrectPair(context, null),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Gõ ra từ bên trái → tự thay bằng từ bên phải. Sửa/xoá tuỳ ý.',
            style: TextStyle(
                fontSize: 12, color: t.textMuted),
          ),
          const SizedBox(height: AppSpacing.sm),
          if (s.autoCorrectPairs.isNotEmpty) ...[
            _autoCorrectSearchBox(context),
            const SizedBox(height: AppSpacing.sm),
          ],
          _autoCorrectList(context),
        ],
      ],
    );
  }

  /// Ô tìm kiếm lọc danh sách cặp tự-sửa theo cả "sai" và "đúng".
  Widget _autoCorrectSearchBox(BuildContext context) {
    final t = context.tokens;
    return Container(
      decoration: surface(t.inset, border: t.outline),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Icon(Iconsax.search_normal, size: 18, color: t.textMuted),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _autoCorrectSearch,
              cursorColor: t.accentText,
              cursorWidth: 2,
              style: TextStyle(
                fontSize: 14,
                color: t.textPrimary,
              ),
              decoration: InputDecoration(
                hintText: 'Tìm từ (sai hoặc đúng)…',
                hintStyle:
                    TextStyle(color: t.textMuted),
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
          if (_autoCorrectSearch.text.isNotEmpty)
            PixelIconButton(
              icon: Iconsax.close_circle,
              iconSize: 15,
              size: 30,
              tooltip: 'Xoá tìm kiếm',
              onPressed: () => _autoCorrectSearch.clear(),
            ),
        ],
      ),
    );
  }

  /// Danh sách cặp tự-sửa (đã lọc theo ô tìm kiếm nếu có).
  Widget _autoCorrectList(BuildContext context) {
    final query = _autoCorrectSearch.text.trim().toLowerCase();
    final pairs = query.isEmpty
        ? s.autoCorrectPairs
        : s.autoCorrectPairs
            .where((p) =>
                p.wrong.toLowerCase().contains(query) ||
                p.right.toLowerCase().contains(query))
            .toList();

    if (s.autoCorrectPairs.isEmpty) {
      return _autoCorrectEmpty(context, '(Chưa có cặp từ nào)');
    }
    if (pairs.isEmpty) {
      return _autoCorrectEmpty(context, 'Không tìm thấy cặp từ nào');
    }
    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: pairs.length,
      itemBuilder: (ctx, i) => _autoCorrectRow(context, pairs[i]),
    );
  }

  Widget _autoCorrectEmpty(BuildContext context, String message) {
    final t = context.tokens;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24),
      alignment: Alignment.center,
      child: Text(
        message,
        style: TextStyle(
          fontSize: 14,
          color: t.textMuted,
        ),
      ),
    );
  }

  Widget _autoCorrectRow(BuildContext context, AutoCorrectPair p) {
    final t = context.tokens;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Container(
        decoration: surface(t.inset, border: t.outline),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: surface(AppColors.red.withValues(alpha: 0.15), radius: AppRadii.small),
              child: Text(
                p.wrong,
                style: TextStyle(
                    fontSize: 14,
                    color: t.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Iconsax.arrow_right, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: surface(AppColors.accent.withValues(alpha: 0.22), radius: AppRadii.small),
                child: Text(
                  p.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 14,
                      color: t.textPrimary),
                ),
              ),
            ),
            const SizedBox(width: 8),
            PixelIconButton(
              icon: Iconsax.edit_2,
              iconSize: 15,
              size: 32,
              tooltip: 'Sửa',
              onPressed: () {
                final i = s.autoCorrectPairs.indexWhere(
                    (e) => e.wrong == p.wrong && e.right == p.right);
                if (i >= 0) _editAutoCorrectPair(context, i);
              },
            ),
            const SizedBox(width: 4),
            PixelIconButton(
              icon: Iconsax.trash,
              iconSize: 15,
              size: 32,
              tooltip: 'Xoá',
              color: t.danger,
              onPressed: () {
                final next = [...s.autoCorrectPairs]..removeWhere(
                    (e) => e.wrong == p.wrong && e.right == p.right);
                _save(s.copyWith(autoCorrectPairs: next));
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editAutoCorrectPair(BuildContext context, int? index) async {
    final existing = index != null ? s.autoCorrectPairs[index] : null;
    final wrongCtrl = TextEditingController(text: existing?.wrong ?? '');
    final rightCtrl = TextEditingController(text: existing?.right ?? '');

    final result = await showDialog<AutoCorrectPair>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: PixelPanel(
              padding: const EdgeInsets.all(18),
              radius: AppRadii.panel,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    index == null ? 'Thêm từ tự sửa' : 'Sửa từ tự sửa',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: t.accentText,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text('Từ gõ sai (vd: giừo)',
                      style: TextStyle(
                          fontSize: 13,
                          color: t.textMuted)),
                  const SizedBox(height: 4),
                  _dialogField(ctx, wrongCtrl, 'giừo'),
                  // Cảnh báo khi "từ gõ sai" thật ra là một từ ĐÚNG chính tả
                  // (vd "dạy", "đẻ") — dễ vô tình biến từ đúng thành từ khác.
                  ListenableBuilder(
                    listenable: wrongCtrl,
                    builder: (ctx, _) {
                      final w = wrongCtrl.text.trim();
                      if (w.isEmpty || !AutoCorrectDictionary.isRealWord(w)) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(Iconsax.warning_2,
                                size: 16, color: t.danger),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                '"$w" là từ đúng chính tả — '
                                'thêm cặp này sẽ tự đổi nó thành từ khác mỗi khi gõ.',
                                style: TextStyle(
                                    fontSize: 12,
                                    color: t.danger),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Text('Từ đúng (vd: giờ)',
                      style: TextStyle(
                          fontSize: 13,
                          color: t.textMuted)),
                  const SizedBox(height: 4),
                  _dialogField(ctx, rightCtrl, 'giờ'),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: 'Huỷ',
                          height: 38,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: PixelButton(
                          label: 'Lưu',
                          color: AppColors.accent,
                          height: 38,
                          onPressed: () {
                            final w = wrongCtrl.text.trim();
                            final r = rightCtrl.text.trim();
                            if (w.isEmpty || r.isEmpty || w == r) return;
                            Navigator.pop(ctx, AutoCorrectPair(wrong: w, right: r));
                          },
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );

    if (result == null) return;
    _save(s.copyWith(
      autoCorrectPairs: upsertByKey(s.autoCorrectPairs, existing?.wrong, result, (p) => p.wrong),
    ));
  }

  // ── Xuất/Nhập danh sách cặp tự-sửa (chuyển giữa các máy) ────────────────
  //
  // Settings không tự đồng bộ giữa các máy; mỗi máy có file riêng. Hai hàm này
  // cho phép ghi danh sách ra file .json và nạp lại ở máy khác.

  /// Xuất danh sách cặp tự-sửa ra file .json do người dùng chọn.
  Future<void> _exportAutoCorrectPairs(BuildContext context) async {
    final pairs = s.autoCorrectPairs;
    if (pairs.isEmpty) return;

    // Định dạng riêng, tự nhận diện khi nhập; vẫn là JSON thuần dễ đọc/sửa tay.
    final payload = <String, dynamic>{
      '_type': 'bowgo.autoCorrectPairs',
      '_version': 1,
      'autoCorrectPairs': pairs.map((p) => p.toJson()).toList(),
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);

    try {
      final location = await getSaveLocation(
        suggestedName: 'bowgo-tu-sua-loi.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (location == null) return; // người dùng huỷ

      var path = location.path;
      if (!path.toLowerCase().endsWith('.json')) path = '$path.json';
      await File(path).writeAsString(jsonStr);

      if (!context.mounted) return;
      _showSnack('Đã xuất ${pairs.length} cặp ra file.');
    } catch (e) {
      if (!context.mounted) return;
      _showSnack('Không xuất được: $e', error: true);
    }
  }

  /// Nhập danh sách cặp tự-sửa từ file .json. Hỏi Gộp hay Ghi đè trước khi áp.
  Future<void> _importAutoCorrectPairs(BuildContext context) async {
    final List<AutoCorrectPair> imported;
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (file == null) return; // người dùng huỷ

      final raw = await file.readAsString();
      imported = _parseImportedPairs(raw);
    } catch (e) {
      if (!context.mounted) return;
      _showSnack('File không hợp lệ: $e', error: true);
      return;
    }

    if (imported.isEmpty) {
      if (!context.mounted) return;
      _showSnack('File không có cặp tự-sửa nào.', error: true);
      return;
    }

    if (!context.mounted) return;
    // Nếu chưa có gì thì nạp thẳng, khỏi hỏi Gộp/Ghi đè.
    if (s.autoCorrectPairs.isEmpty) {
      _save(s.copyWith(autoCorrectPairs: imported));
      _showSnack('Đã nhập ${imported.length} cặp.');
      return;
    }

    final mode = await _askImportMode(context, imported.length);
    if (mode == null) return; // huỷ

    if (mode == _ImportMode.replace) {
      _save(s.copyWith(autoCorrectPairs: imported));
      _showSnack('Đã thay bằng ${imported.length} cặp từ file.');
      return;
    }

    // Gộp: giữ cặp cũ, cặp mới trùng vế 'wrong' thì ghi đè theo file.
    final byWrong = <String, AutoCorrectPair>{
      for (final p in s.autoCorrectPairs) p.wrong: p,
    };
    // Chốt trạng thái GỐC (trước khi nạp) để đếm cho đúng: nếu file có nhiều cặp
    // trùng cùng 'wrong', mỗi 'wrong' chỉ tính một lần — so với danh sách cũ,
    // không so với cặp vừa nạp trong cùng vòng lặp.
    final originalByWrong = Map<String, AutoCorrectPair>.of(byWrong);
    final touched = <String>{}; // các 'wrong' đã tính rồi, tránh đếm trùng
    var added = 0;
    var updated = 0;
    for (final p in imported) {
      if (touched.add(p.wrong)) {
        final old = originalByWrong[p.wrong];
        if (old == null) {
          added++;
        } else if (old.right != p.right) {
          updated++;
        }
      }
      byWrong[p.wrong] = p;
    }
    _save(s.copyWith(autoCorrectPairs: byWrong.values.toList()));
    _showSnack('Đã gộp: thêm $added, cập nhật $updated cặp.');
  }

  /// Bóc danh sách cặp từ nội dung file. Chấp nhận cả file xuất riêng lẫn
  /// file settings.json đầy đủ (đều có khoá "autoCorrectPairs").
  List<AutoCorrectPair> _parseImportedPairs(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) throw const FormatException('Không phải JSON hợp lệ');
    final list = decoded['autoCorrectPairs'];
    if (list is! List) throw const FormatException('Thiếu "autoCorrectPairs"');

    final result = <AutoCorrectPair>[];
    for (final item in list) {
      if (item is! Map) continue;
      final wrong = (item['wrong'] as String?)?.trim() ?? '';
      final right = (item['right'] as String?)?.trim() ?? '';
      if (wrong.isEmpty || right.isEmpty || wrong == right) continue;
      result.add(AutoCorrectPair(wrong: wrong, right: right));
    }
    return result;
  }

  // ── Sao lưu / khôi phục TOÀN BỘ cấu hình ──────────────────────────────────

  /// Xuất toàn bộ cài đặt ra 1 file JSON. Bọc `_type`/`_version` để nhận diện khi
  /// nhập; body chính là `settings.toJson()` (đầy đủ mọi khoá). KHÔNG kèm `perApp`
  /// vì đó là bộ nhớ riêng từng máy (do bộ gõ quản lý).
  Future<void> _exportAllSettings(BuildContext context) async {
    final body = s.toJson()..remove('perApp');
    final payload = <String, dynamic>{
      '_type': 'bowgo.settings',
      '_version': 1,
      'settings': body,
    };
    final jsonStr = const JsonEncoder.withIndent('  ').convert(payload);

    try {
      final location = await getSaveLocation(
        suggestedName: 'bowgo-cai-dat.json',
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (location == null) return; // người dùng huỷ

      var path = location.path;
      if (!path.toLowerCase().endsWith('.json')) path = '$path.json';
      await File(path).writeAsString(jsonStr);

      if (!context.mounted) return;
      _showSnack('Đã xuất toàn bộ cài đặt ra file.');
    } catch (e) {
      if (!context.mounted) return;
      _showSnack('Không xuất được: $e', error: true);
    }
  }

  /// Nhập toàn bộ cài đặt từ file đã xuất. Ghi đè cấu hình hiện tại (có xác nhận),
  /// nhưng GIỮ NGUYÊN `perApp` của máy này. Chấp nhận cả file bọc `_type` lẫn file
  /// settings.json thô.
  Future<void> _importAllSettings(BuildContext context) async {
    final BowSettings imported;
    try {
      final file = await openFile(
        acceptedTypeGroups: const [
          XTypeGroup(label: 'JSON', extensions: ['json']),
        ],
      );
      if (file == null) return; // người dùng huỷ

      final raw = await file.readAsString();
      final decoded = jsonDecode(raw);
      if (decoded is! Map) throw const FormatException('Không phải JSON hợp lệ');
      // File bọc -> lấy trường "settings"; file thô -> dùng thẳng.
      final map = decoded['settings'] is Map
          ? (decoded['settings'] as Map).cast<String, dynamic>()
          : decoded.cast<String, dynamic>();
      imported = BowSettings.fromJson(map);
    } catch (e) {
      if (!context.mounted) return;
      _showSnack('File không hợp lệ: $e', error: true);
      return;
    }

    if (!context.mounted) return;
    final ok = await _confirmImportAll(context);
    if (ok != true) return;

    // Giữ perApp hiện tại (bộ nhớ riêng máy) — không nằm trong file xuất.
    _save(imported.copyWith(perApp: s.perApp));
    _showSnack('Đã khôi phục toàn bộ cài đặt từ file.');
  }

  /// Xác nhận trước khi ghi đè toàn bộ cấu hình (thao tác không hoàn tác được).
  /// Dùng lại hộp thoại chung [_confirmDialog] cho đồng bộ phong cách.
  Future<bool?> _confirmImportAll(BuildContext context) {
    return _confirmDialog(
      context,
      title: 'Ghi đè toàn bộ cài đặt?',
      message: 'Cấu hình hiện tại (bộ gõ, gõ tắt, tự sửa lỗi, phím tắt…) sẽ bị '
          'thay bằng nội dung trong file. Thao tác này không hoàn tác được.',
      confirmLabel: 'Ghi đè',
    );
  }

  /// Hỏi người dùng chọn Gộp hay Ghi đè khi nhập vào danh sách đã có sẵn.
  Future<_ImportMode?> _askImportMode(BuildContext context, int count) {
    return showDialog<_ImportMode>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return Dialog(
          backgroundColor: Colors.transparent,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 380),
            child: PixelPanel(
              padding: const EdgeInsets.all(18),
              radius: AppRadii.panel,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Nhập $count cặp',
                      style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: t.accentText)),
                  const SizedBox(height: 12),
                  Text(
                    'Bạn đã có ${s.autoCorrectPairs.length} cặp. Chọn cách nhập:\n\n'
                    '• Gộp: giữ cặp cũ, thêm cặp mới (trùng thì lấy theo file).\n'
                    '• Ghi đè: xoá hết cặp cũ, chỉ giữ nội dung trong file.',
                    style: TextStyle(
                        fontSize: 13,
                        height: 1.4,
                        color: t.textSecondary),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: PixelButton(
                          label: 'Huỷ',
                          height: 38,
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PixelButton(
                          label: 'Ghi đè',
                          color: AppColors.red,
                          height: 38,
                          onPressed: () => Navigator.pop(ctx, _ImportMode.replace),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: PixelButton(
                          label: 'Gộp',
                          color: AppColors.accent,
                          height: 38,
                          onPressed: () => Navigator.pop(ctx, _ImportMode.merge),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  // ── Tab 5: Chuyển mã (Integrated Convert Tool) ──────────────────────────

  Widget _buildConvertTab(BuildContext context) {
    final t = context.tokens;
    final out = _convertOutput;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Chuyển đổi bảng mã'),
        const SizedBox(height: AppSpacing.sm),
        Row(
          children: [
            Expanded(child: _codeDropdown(context, _from, (v) => setState(() => _from = v))),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 8),
              child: Icon(Iconsax.arrow_right, size: 16),
            ),
            Expanded(child: _codeDropdown(context, _to, (v) => setState(() => _to = v))),
          ],
        ),
        _tabDivider(),

        _tabSectionTitle('Phép biến đổi chữ'),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: AppSpacing.xs,
          runSpacing: AppSpacing.xs,
          children: [
            _opChip(context, _Op.none, 'Giữ nguyên'),
            _opChip(context, _Op.removeDiacritics, 'Bỏ dấu'),
            _opChip(context, _Op.upper, 'Hoa hết'),
            _opChip(context, _Op.lower, 'Thường hết'),
            _opChip(context, _Op.capWords, 'Hoa mỗi từ'),
            _opChip(context, _Op.capFirst, 'Hoa đầu câu'),
          ],
        ),
        _tabDivider(),

        _tabSectionTitle('Văn bản nguồn'),
        const SizedBox(height: AppSpacing.sm),
        Container(
          decoration: surface(t.inset, border: t.outline),
          padding: const EdgeInsets.symmetric(horizontal: 10),
          child: TextField(
            controller: _input,
            maxLines: 3,
            minLines: 2,
            cursorColor: t.accentText,
            cursorWidth: 2,
            style: TextStyle(
                fontSize: 14,
                color: t.textPrimary),
            decoration: InputDecoration(
              hintText: 'Dán hoặc nhập văn bản gốc tại đây…',
              hintStyle: TextStyle(
                  color: t.textMuted),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10),
            ),
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Kết quả biến đổi'),
        const SizedBox(height: AppSpacing.sm),
        Container(
          constraints: const BoxConstraints(minHeight: 56),
          decoration: surface(AppColors.accent.withValues(alpha: 0.22), border: t.accentText),
          padding: const EdgeInsets.all(10),
          alignment: Alignment.topLeft,
          child: SelectableText(
            out.isEmpty ? '—' : out,
            style: TextStyle(
              fontSize: 14,
              color: out.isEmpty ? t.textMuted : t.textPrimary,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PixelButton(
          label: 'Copy kết quả',
          icon: Iconsax.copy,
          color: AppColors.accent,
          height: 38,
          onPressed: out.isEmpty
              ? null
              : () {
                  Clipboard.setData(ClipboardData(text: out));
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Đã copy kết quả vào clipboard'),
                      duration: Duration(seconds: 1),
                    ),
                  );
                },
        ),
      ],
    );
  }

  Widget _codeDropdown(
      BuildContext context, CodeTable value, ValueChanged<CodeTable> onChanged) {
    final t = context.tokens;
    return Container(
      decoration: surface(t.inset, border: t.outline),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<CodeTable>(
          value: value,
          isExpanded: true,
          dropdownColor: t.panel,
          borderRadius: BorderRadius.circular(AppRadii.control),
          // Lấy từ theme: style này THAY hẳn style kế thừa, thiếu thì mất font.
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: t.textPrimary),
          items: const [
            DropdownMenuItem(value: CodeTable.unicode, child: Text('Unicode')),
            DropdownMenuItem(value: CodeTable.tcvn3, child: Text('TCVN3 (ABC)')),
            DropdownMenuItem(
                value: CodeTable.vniWindows, child: Text('VNI-Windows')),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _opChip(BuildContext context, _Op op, String label) {
    final selected = _op == op;
    final t = context.tokens;
    return GestureDetector(
      onTap: () => setState(() => _op = op),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: surface(selected ? AppColors.accent : t.inset, border: t.outline),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            color: selected ? AppColors.onAccent : t.textSecondary,
          ),
        ),
      ),
    );
  }

  // ── Tab 6: Thông tin ────────────────────────────────────────────────────

  // ── Tab: Thống kê gõ ────────────────────────────────────────────────────

  Widget _buildStatsTab(BuildContext context) {
    final t = context.tokens;
    final st = _stats.value;

    if (!st.known) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tabSectionTitle('Thống kê gõ'),
          const SizedBox(height: AppSpacing.sm),
          _buildPixelInfoCard(
            context,
            'Chưa có số liệu',
            'Hãy mở bộ gõ Bow Go và gõ vài từ. Sau đó số liệu sẽ hiện ở đây '
                '(cập nhật mỗi vài giây). Mọi thống kê chỉ lưu trên máy này.',
          ),
        ],
      );
    }

    final ratioPct = (st.vietRatio * 100).round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Chuỗi ngày (streak) — điểm nhấn tạo động lực.
        _buildStreakBanner(context, st.streak, st.wordsToday),
        _tabDivider(),

        _tabSectionTitle('Tổng quan'),
        const SizedBox(height: AppSpacing.sm),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            _buildStatCard(context, Iconsax.keyboard, 'Phím đã gõ',
                _formatCount(st.keystrokes), t.accentText),
            _buildStatCard(context, Iconsax.text, 'Từ tiếng Việt',
                _formatCount(st.vietWords), t.accentText),
            _buildStatCard(context, Iconsax.flash, 'Phím tiết kiệm',
                _formatCount(st.charsSaved), t.warning),
            _buildStatCard(context, Iconsax.chart, 'Tỉ lệ tiếng Việt',
                '$ratioPct%', t.accentText),
          ],
        ),
        _tabDivider(),

        _buildPixelInfoCard(
          context,
          'Riêng tư tuyệt đối',
          'Thống kê chỉ đếm SỐ LƯỢNG (phím, từ) — KHÔNG lưu nội dung bạn gõ, '
              'KHÔNG gửi đi đâu. Tất cả nằm trong file stats.json trên máy này. '
              '"Phím tiết kiệm" là số ký tự bạn khỏi phải gõ nhờ gõ tắt & emoji.',
        ),
      ],
    );
  }

  /// Banner chuỗi ngày liên tiếp (streak) — to, nổi bật, tạo động lực.
  Widget _buildStreakBanner(BuildContext context, int streak, int wordsToday) {
    final t = context.tokens;
    return PixelPanel(
      padding: const EdgeInsets.all(16),
      fill: t.inset,
      borderColor: t.danger,
      child: Row(
        children: [
          Icon(Iconsax.flash_1, color: t.danger, size: 32),
          const SizedBox(width: 14),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$streak ngày liên tiếp',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: t.danger,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                streak > 0
                    ? 'Hôm nay đã gõ $wordsToday từ tiếng Việt. Giữ chuỗi nhé!'
                    : 'Gõ tiếng Việt hôm nay để bắt đầu chuỗi ngày.',
                style: TextStyle(
                  fontSize: 13,
                  color: t.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Ô số liệu: icon + nhãn + số lớn, viền màu theo loại.
  Widget _buildStatCard(BuildContext context, IconData icon, String label,
      String value, Color color) {
    final t = context.tokens;
    return SizedBox(
      width: 175,
      child: PixelPanel(
        padding: const EdgeInsets.all(14),
        fill: t.inset,
        borderColor: color,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: color, size: 14),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      color: t.textSecondary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.w600,
                fontSize: 22,
                color: t.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Định dạng số lớn gọn: 1234 -> "1.234", 1_200_000 -> "1.2M".
  String _formatCount(int n) {
    if (n >= 1000000) {
      final m = n / 1000000;
      return '${m.toStringAsFixed(m >= 10 ? 0 : 1)}M';
    }
    final str = n.toString();
    // Chèn dấu chấm ngăn cách hàng nghìn (kiểu VN).
    final buf = StringBuffer();
    for (var i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) buf.write('.');
      buf.write(str[i]);
    }
    return buf.toString();
  }

  // ── Tab: Sửa lỗi ────────────────────────────────────────────────────────

  Widget _buildTroubleshootTab(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Trạng thái quyền ──────────────────────────────────────────────
        _tabSectionTitle('Trạng thái quyền'),
        const SizedBox(height: AppSpacing.sm),
        _buildPermissionStatus(context),
        _tabDivider(),

        _tabSectionTitle('Khi gõ không được tiếng Việt'),
        const SizedBox(height: AppSpacing.sm),
        PixelPanel(
          padding: const EdgeInsets.all(16),
          fill: t.inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Nếu bộ gõ bỗng không nhận tiếng Việt (icon hiện EN, gõ ra '
                'tiếng Anh thô), thử lần lượt 2 bước dưới đây.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: t.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _tabDivider(),

        // Bước 1: nhẹ
        _tabSectionTitle('Bước 1: khởi động lại bộ gõ'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Khởi động lại bộ gõ',
          subtitle: 'Bật lại engine khi bị treo (không đụng quyền)',
          control: PixelButton(
            label: 'Chạy',
            icon: Iconsax.refresh,
            small: true,
            expand: false,
            height: 32,
            onPressed: _restartEngine,
          ),
        ),
        _tabDivider(),

        // Bước 2: mạnh
        _tabSectionTitle('Bước 2: sửa lỗi quyền'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Reset & cấp lại quyền',
          subtitle: 'Khi đã cấp quyền mà vẫn không gõ được',
          control: PixelButton(
            label: 'Sửa',
            icon: Iconsax.lock,
            color: AppColors.red,
            small: true,
            expand: false,
            height: 32,
            onPressed: () => _repairPermissions(context),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PixelPanel(
          padding: const EdgeInsets.all(14),
          fill: t.inset,
          child: Text(
            'Vì sao cần "Sửa lỗi quyền"? Mỗi lần cập nhật app, macOS có thể '
            'quên quyền cũ dù công tắc vẫn xanh. Thao tác này xoá quyền cũ rồi '
            'mở Cài đặt để bạn bật lại — gắn quyền với bản app hiện tại.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: t.textMuted,
            ),
          ),
        ),
        _tabDivider(),

        // ── Sao lưu & khôi phục toàn bộ cấu hình ─────────────────────────
        _tabSectionTitle('Sao lưu & khôi phục'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Xuất toàn bộ cài đặt',
          subtitle: 'Lưu bộ gõ + gõ tắt + tự sửa lỗi + phím tắt ra 1 file',
          control: PixelButton(
            label: 'Xuất',
            icon: Iconsax.export_1,
            small: true,
            expand: false,
            height: 32,
            onPressed: () => _exportAllSettings(context),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Nhập cài đặt từ file',
          subtitle: 'Khôi phục cấu hình đã xuất (đổi máy / cài lại)',
          control: PixelButton(
            label: 'Nhập',
            icon: Iconsax.import_1,
            color: AppColors.accent,
            small: true,
            expand: false,
            height: 32,
            onPressed: () => _importAllSettings(context),
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        PixelPanel(
          padding: const EdgeInsets.all(14),
          fill: t.inset,
          child: Text(
            'File xuất là JSON thuần, gồm mọi cài đặt trừ bộ nhớ bật/tắt theo app '
            '(perApp) — cái đó riêng từng máy. Nhập vào sẽ ghi đè cấu hình hiện tại.',
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: t.textMuted,
            ),
          ),
        ),
      ],
    );
  }

  /// Khối "Trạng thái quyền": cho biết quyền nào đã/chưa cấp, ngay trong app.
  /// Dữ liệu do bộ gõ Swift ghi ra status.json, cập nhật mỗi vài giây.
  Widget _buildPermissionStatus(BuildContext context) {
    final t = context.tokens;
    final st = _permStatus.value;

    if (!st.known) {
      // Chưa đọc được status (bộ gõ chưa chạy lần nào trên máy này).
      return PixelPanel(
        padding: const EdgeInsets.all(14),
        fill: t.inset,
        child: Text(
          'Chưa rõ trạng thái quyền — hãy mở bộ gõ Bow Go ít nhất một lần. '
          'Sau khi bộ gõ chạy, mục này sẽ hiện quyền nào đã/chưa cấp.',
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: t.textMuted,
          ),
        ),
      );
    }

    return PixelPanel(
      padding: const EdgeInsets.all(16),
      fill: t.inset,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (st.ready)
            _permSummaryLine(
              context,
              ok: true,
              text: 'Đã cấp đủ quyền — bộ gõ sẵn sàng hoạt động.',
            )
          else
            _permSummaryLine(
              context,
              ok: false,
              text: 'Còn thiếu quyền — bộ gõ chưa gõ được tiếng Việt.',
            ),
          const SizedBox(height: AppSpacing.sm),
          _permissionRow(
            context,
            label: 'Accessibility (Trợ năng)',
            sub: 'Để gõ thay ký tự vào ứng dụng khác',
            granted: st.accessibility,
            settingsUrl:
                'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility',
          ),
          const SizedBox(height: AppSpacing.sm),
          _permissionRow(
            context,
            label: 'Input Monitoring (Giám sát đầu vào)',
            sub: 'Để đọc phím bạn gõ',
            granted: st.inputMonitoring,
            settingsUrl:
                'x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent',
          ),
          const SizedBox(height: AppSpacing.sm),
          _permissionRow(
            context,
            label: 'Screen Recording (Ghi màn hình)',
            sub: 'Chỉ cần cho tính năng chụp màn hình',
            granted: st.screenRecording,
            settingsUrl:
                'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture',
          ),
        ],
      ),
    );
  }

  /// Dòng tóm tắt trên cùng (đủ quyền / thiếu quyền).
  Widget _permSummaryLine(BuildContext context,
      {required bool ok, required String text}) {
    final t = context.tokens;
    return Row(
      children: [
        Icon(
          ok ? Iconsax.tick_circle : Iconsax.danger,
          color: ok ? t.accentText : t.danger,
          size: 20,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: context.tokens.textPrimary,
            ),
          ),
        ),
      ],
    );
  }

  /// Một dòng quyền: trạng thái đã/chưa cấp + nút mở trang Settings tương ứng.
  Widget _permissionRow(
    BuildContext context, {
    required String label,
    required String sub,
    required bool granted,
    required String settingsUrl,
  }) {
    final t = context.tokens;
    return Row(
      children: [
        Icon(
          granted ? Iconsax.tick_circle : Iconsax.close_circle,
          color: granted ? t.accentText : t.danger,
          size: 18,
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: t.textPrimary,
                ),
              ),
              Text(
                granted ? 'Đã cấp' : sub,
                style: TextStyle(
                  fontSize: 12,
                  color: granted ? t.accentText : t.textMuted,
                ),
              ),
            ],
          ),
        ),
        if (!granted)
          PixelButton(
            label: 'Cấp',
            icon: Iconsax.export_3,
            small: true,
            expand: false,
            height: 32,
            onPressed: () => _openSettingsUrl(settingsUrl),
          ),
      ],
    );
  }

  /// Mở một trang con trong System Settings.
  Future<void> _openSettingsUrl(String url) async {
    // Sửa lỗi quyền là luồng đặc thù macOS (TCC). Trên Windows không có bước này.
    if (!Platform.isMacOS) {
      if (mounted) _showSnack('Chức năng này chỉ có trên macOS.');
      return;
    }
    try {
      await Process.run('open', [url]);
      // Đọc lại trạng thái sớm để UI cập nhật ngay sau khi người dùng bật quyền.
      await _permStatus.refresh();
    } catch (_) {
      if (mounted) _showSnack('Không mở được Cài đặt.');
    }
  }

  /// Bước 1 — nhẹ: bảo bộ gõ Swift tự khởi động lại qua menu/relaunch.
  /// Cách đơn giản & chắc: kill tiến trình "Bow Go" để nó được mở lại sạch.
  Future<void> _restartEngine() async {
    if (!Platform.isMacOS) {
      // Trên Windows: bộ gõ là DLL TSF do Windows nạp; "khởi động lại" tương
      // đương chọn lại bộ gõ khác rồi chọn lại (Win+Space), không cần ở đây.
      if (mounted) _showSnack('Trên Windows: đổi bộ gõ bằng Win+Space nếu cần.');
      return;
    }
    try {
      // Bộ gõ Swift có healthCheck tự bật lại tap; cách chắc là relaunch nó.
      await Process.run('pkill', ['-x', 'Bow Go']);
      // Mở lại app bộ gõ (đường dẫn cài chuẩn).
      await Process.run('open', ['-n', '/Applications/Bow Go.app']);
      if (mounted) {
        _showSnack('Đã khởi động lại bộ gõ.');
      }
    } catch (_) {
      if (mounted) _showSnack('Không khởi động lại được — thử qua menu bar.');
    }
  }

  /// Bước 2 — mạnh: reset quyền TCC cho bộ gõ rồi mở Settings + relaunch.
  Future<void> _repairPermissions(BuildContext context) async {
    if (!Platform.isMacOS) {
      if (mounted) _showSnack('Sửa lỗi quyền chỉ áp dụng cho macOS.');
      return;
    }
    final ok = await _confirmDialog(
      context,
      title: 'Sửa lỗi quyền?',
      message: 'Sẽ xoá quyền cũ của Bow Go (Accessibility + Input Monitoring '
          '+ Screen Recording), mở Cài đặt để bạn bật lại, rồi khởi động lại bộ gõ.',
      confirmLabel: 'Sửa ngay',
    );
    if (!ok) return;

    const bundleId = 'com.bowgo.keyboard';
    // ScreenCapture = Ghi màn hình (tính năng chụp màn hình) — cũng "mồ côi"
    // sau mỗi lần build lại như 2 quyền gõ phím.
    for (final service in ['Accessibility', 'ListenEvent', 'PostEvent', 'ScreenCapture']) {
      try {
        await Process.run('tccutil', ['reset', service, bundleId]);
      } catch (_) {/* bỏ qua */}
    }

    // Mở các trang Settings liên quan — System Settings chỉ hiện 1 trang mỗi
    // lúc, mở Screen Recording trước để 2 quyền gõ phím nằm trên cùng.
    await Process.run('open', [
      'x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture'
    ]);
    await Process.run('open', [
      'x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent'
    ]);
    await Process.run('open', [
      'x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility'
    ]);

    // Khởi động lại bộ gõ để gắn quyền mới.
    await Process.run('pkill', ['-x', 'Bow Go']);
    await Process.run('open', ['-n', '/Applications/Bow Go.app']);

    if (mounted) {
      _showSnack('Đã reset quyền. Bật lại Bow Go trong Cài đặt vừa mở.');
    }
  }

  void _showSnack(String msg, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: error ? AppColors.red : null,
      ),
    );
  }

  Future<bool> _confirmDialog(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    final t = context.tokens;
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        child: PixelPanel(
          padding: const EdgeInsets.all(18),
          radius: AppRadii.panel,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 15,
                  color: t.danger,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: t.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: PixelButton(
                      label: 'Huỷ',
                      height: 38,
                      onPressed: () => Navigator.of(ctx).pop(false),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: PixelButton(
                      label: confirmLabel,
                      color: AppColors.red,
                      height: 38,
                      onPressed: () => Navigator.of(ctx).pop(true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
    return result ?? false;
  }

  // ── Tab: Cập nhật ────────────────────────────────────────────────────────

  /// Gọi GitHub Releases để kiểm tra bản mới, cập nhật UI theo trạng thái.
  Future<void> _checkForUpdates() async {
    if (_update.state == UpdateState.checking) return;
    setState(() {
      _update = UpdateResult.checking;
      _updateCheckSeq++; // đổi key → card kết quả fade-in lại mỗi lần kiểm tra
    });
    final result = await UpdateService.instance.check();
    if (mounted) setState(() => _update = result);
  }

  Widget _buildUpdateTab(BuildContext context) {
    final t = context.tokens;
    final checking = _update.state == UpdateState.checking;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Phiên bản hiện tại'),
        const SizedBox(height: AppSpacing.sm),
        PixelPanel(
          padding: const EdgeInsets.all(16),
          fill: t.inset,
          child: Row(
            children: [
              const _AppBadge(),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Bow Go',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: t.accentText,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Phiên bản v$kAppVersion',
                      style: TextStyle(
                        fontSize: 13,
                        color: t.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Kiểm tra bản mới'),
        const SizedBox(height: AppSpacing.sm),
        SettingRow(
          title: 'Kiểm tra cập nhật',
          subtitle: 'Hỏi GitHub xem đã có bản mới hơn chưa',
          control: PixelButton(
            label: checking ? 'Đang kiểm…' : 'Kiểm tra',
            icon: Iconsax.cloud_change,
            small: true,
            expand: false,
            height: 32,
            onPressed: checking ? null : _checkForUpdates,
          ),
        ),
        const SizedBox(height: AppSpacing.sm),
        _buildUpdateStatus(context),
      ],
    );
  }

  /// Khối kết quả kiểm tra cập nhật (thay đổi theo _update.state).
  Widget _buildUpdateStatus(BuildContext context) {
    final t = context.tokens;

    switch (_update.state) {
      case UpdateState.idle:
        return const SizedBox.shrink();

      case UpdateState.checking:
        return PixelPanel(
          padding: const EdgeInsets.all(14),
          fill: t.inset,
          child: Row(
            children: [
              SizedBox(
                width: 120,
                child: LinearProgressIndicator(
                  color: t.accentText,
                  backgroundColor: t.selected,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Đang hỏi GitHub…',
                  style: TextStyle(
                    fontSize: 13,
                    color: t.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        );

      case UpdateState.upToDate:
        // Card kết quả hiện dần cho mượt (không nhảy đột ngột).
        return PixelFadeIn(
          key: ValueKey(_updateCheckSeq),
          child: _buildUpdateResultCard(
            context,
            icon: Iconsax.tick_circle,
            color: t.accentText,
            text: 'Bạn đang dùng bản mới nhất (v$kAppVersion).',
          ),
        );

      case UpdateState.updateAvailable:
        return PixelFadeIn(
          key: ValueKey(_updateCheckSeq),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildUpdateResultCard(
                context,
                icon: Iconsax.arrow_circle_up,
                color: t.warning,
                text: 'Đã có bản mới: v${_update.latestVersion}. '
                    'Bạn đang dùng v$kAppVersion.',
              ),
              if (_update.releaseUrl != null) ...[
                const SizedBox(height: AppSpacing.sm),
                PixelButton(
                  label: 'Tải bản mới',
                  icon: Iconsax.export_3,
                  color: AppColors.accent,
                  height: 38,
                  onPressed: () => _openSettingsUrl(_update.releaseUrl!),
                ),
              ],
            ],
          ),
        );

      case UpdateState.error:
        return PixelFadeIn(
          key: ValueKey(_updateCheckSeq),
          child: _buildUpdateResultCard(
            context,
            icon: Iconsax.danger,
            color: AppColors.red,
            text: _update.message ?? 'Không kiểm tra được cập nhật.',
          ),
        );
    }
  }

  Widget _buildUpdateResultCard(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String text,
  }) {
    final t = context.tokens;
    return PixelPanel(
      padding: const EdgeInsets.all(16),
      fill: t.inset,
      borderColor: color,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: t.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAboutTab(BuildContext context) {
    final t = context.tokens;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _tabSectionTitle('Về Bow Go'),
        const SizedBox(height: AppSpacing.sm),
        PixelPanel(
          padding: const EdgeInsets.all(16),
          fill: t.inset,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Bow Go',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontSize: 22,
                  color: t.accentText,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Phiên bản v$kAppVersion',
                style: TextStyle(
                  fontSize: 13,
                  color: t.textMuted,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'Bộ gõ tiếng Việt mã nguồn mở cho macOS và Windows.',
                style: TextStyle(
                  fontSize: 14,
                  color: t.textSecondary,
                ),
              ),
            ],
          ),
        ),
        _tabDivider(),

        _tabSectionTitle('Đường dẫn cấu hình'),
        const SizedBox(height: AppSpacing.xs),
        SelectableText(
          _service.path,
          style: TextStyle(
            fontSize: 13,
            color: t.textMuted,
          ),
        ),
      ],
    );
  }

  // ── Macro Row & dialogs ─────────────────────────────────────────────────

  Widget _macroRow(BuildContext context, int index) {
    final t = context.tokens;
    final m = s.macros[index];
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Container(
        decoration: surface(t.inset, border: t.outline),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: surface(AppColors.accent.withValues(alpha: 0.22), radius: AppRadii.small),
              child: Text(
                m.keyword,
                style: TextStyle(
                    fontSize: 14,
                    color: t.textPrimary),
              ),
            ),
            const SizedBox(width: 8),
            const Icon(Iconsax.arrow_right, size: 16),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                m.type == 'staticText' ? m.content : '${m.content}  (${m.type})',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 14,
                    color: t.textSecondary),
              ),
            ),
            PixelIconButton(
              icon: Iconsax.edit_2,
              iconSize: 15,
              size: 32,
              tooltip: 'Sửa',
              onPressed: () => _editMacro(context, index),
            ),
            const SizedBox(width: 4),
            PixelIconButton(
              icon: Iconsax.trash,
              iconSize: 15,
              size: 32,
              tooltip: 'Xoá',
              color: t.danger,
              onPressed: () {
                final next = [...s.macros]..removeAt(index);
                _save(s.copyWith(macros: next));
              },
            ),
          ],
        ),
      ),
    );
  }

  /// Dialog sửa MODEL của hãng AI đang chọn (Claude/OpenAI). Để trống -> về mặc định.
  Future<void> _editAIModel(BuildContext context) async {
    final isOpenAI = s.aiProvider == 'openai';
    final current = isOpenAI ? s.aiOpenAIModel : s.aiClaudeModel;
    final defaultModel = isOpenAI ? 'gpt-4o' : 'claude-opus-4-8';
    final ctrl = TextEditingController(text: current);

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return AlertDialog(
          title: Text(isOpenAI ? 'Model OpenAI' : 'Model Claude'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tên model (để trống = mặc định $defaultModel)',
                  style: Theme.of(ctx)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: t.textMuted, fontSize: 13)),
              const SizedBox(height: 4),
              _dialogField(ctx, ctrl, defaultModel),
            ],
          ),
          actions: [
            PixelButton(
              label: 'Huỷ',
              small: true,
              expand: false,
              height: 32,
              onPressed: () => Navigator.pop(ctx),
            ),
            PixelButton(
              label: 'Lưu',
              color: AppColors.accent,
              small: true,
              expand: false,
              height: 32,
              onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            ),
          ],
        );
      },
    );

    if (result == null) return;
    final model = result.isEmpty ? defaultModel : result;
    _save(isOpenAI
        ? s.copyWith(aiOpenAIModel: model)
        : s.copyWith(aiClaudeModel: model));
  }

  Future<void> _editMacro(BuildContext context, int? index) async {
    final existing = index != null ? s.macros[index] : null;
    final keywordCtrl = TextEditingController(text: existing?.keyword ?? '');
    final contentCtrl = TextEditingController(text: existing?.content ?? '');
    var type = existing?.type ?? 'staticText';

    final result = await showDialog<MacroEntry>(
      context: context,
      builder: (ctx) {
        final t = ctx.tokens;
        return StatefulBuilder(
          builder: (ctx, setDialog) {
            // Gợi ý nội dung theo loại đang chọn.
            final contentHint = switch (type) {
              'date' => 'dd/MM/yyyy',
              'time' => 'HH:mm:ss',
              'dateTime' => 'dd/MM/yyyy HH:mm',
              'random' => 'a, b, c',
              'counter' => '#',
              'calc' => '150000*3',
              'clipboard' => '(không cần — dán clipboard)',
              _ => 'Việt Nam',
            };
            return AlertDialog(
              title: Text(index == null ? 'Thêm gõ tắt' : 'Sửa gõ tắt'),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Từ khoá (vd: vn)',
                      style: Theme.of(ctx)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: t.textMuted, fontSize: 13)),
                  const SizedBox(height: 4),
                  _dialogField(ctx, keywordCtrl, 'vn'),
                  const SizedBox(height: 12),
                  Text('Loại',
                      style: Theme.of(ctx)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: t.textMuted, fontSize: 13)),
                  const SizedBox(height: 4),
                  _macroTypeDropdown(ctx, type, (v) => setDialog(() => type = v)),
                  const SizedBox(height: 12),
                  Text('Nội dung',
                      style: Theme.of(ctx)
                          .textTheme
                          .bodyMedium
                          ?.copyWith(color: t.textMuted, fontSize: 13)),
                  const SizedBox(height: 4),
                  // Loại clipboard không cần nội dung.
                  if (type == 'clipboard')
                    Text('Sẽ dán nội dung đang copy khi gõ từ khoá.',
                        style: Theme.of(ctx)
                            .textTheme
                            .bodyMedium
                            ?.copyWith(color: t.textMuted, fontSize: 13))
                  else
                    _dialogField(ctx, contentCtrl, contentHint),
                ],
              ),
              actions: [
                PixelButton(
                  label: 'Huỷ',
                  small: true,
                  expand: false,
                  height: 32,
                  onPressed: () => Navigator.pop(ctx),
                ),
                PixelButton(
                  label: 'Lưu',
                  color: AppColors.accent,
                  small: true,
                  expand: false,
                  height: 32,
                  onPressed: () {
                    final kw = keywordCtrl.text.trim();
                    final ct = type == 'clipboard' ? '' : contentCtrl.text;
                    if (kw.isEmpty) return;
                    Navigator.pop(ctx, MacroEntry(keyword: kw, content: ct, type: type));
                  },
                ),
              ],
            );
          },
        );
      },
    );

    if (result == null) return;
    _save(s.copyWith(macros: upsertByKey(s.macros, existing?.keyword, result, (m) => m.keyword)));
  }

  /// Dropdown chọn LOẠI macro. Giá trị chuỗi khớp `type` phía Swift (parseMacroType).
  Widget _macroTypeDropdown(
      BuildContext context, String value, ValueChanged<String> onChanged) {
    final t = context.tokens;
    const options = <(String, String)>[
      ('staticText', 'Văn bản cố định'),
      ('date', 'Ngày'),
      ('time', 'Giờ'),
      ('dateTime', 'Ngày giờ'),
      ('random', 'Ngẫu nhiên'),
      ('counter', 'Bộ đếm'),
      ('clipboard', 'Dán clipboard'),
      ('calc', 'Tính toán'),
    ];
    return Container(
      decoration: surface(t.inset, border: t.outline),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          dropdownColor: t.panel,
          borderRadius: BorderRadius.circular(AppRadii.control),
          // Lấy từ theme: style này THAY hẳn style kế thừa, thiếu thì mất font.
          style: Theme.of(context)
              .textTheme
              .bodyMedium
              ?.copyWith(color: t.textPrimary),
          items: [
            for (final (val, label) in options)
              DropdownMenuItem(value: val, child: Text(label)),
          ],
          onChanged: (v) {
            if (v != null) onChanged(v);
          },
        ),
      ),
    );
  }

  Widget _dialogField(BuildContext context, TextEditingController ctrl, String hint) {
    final t = context.tokens;
    return Container(
      decoration: surface(t.inset, border: t.outline),
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: TextField(
        controller: ctrl,
        cursorColor: t.accentText,
        cursorWidth: 2,
        style: TextStyle(
            fontSize: 14, color: t.textPrimary),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: t.textMuted),
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
        ),
      ),
    );
  }

  Widget _footer(BuildContext context) {
    final t = context.tokens;
    return Text(
      'Tự động lưu • Swift & Flutter đồng bộ cấu hình',
      textAlign: TextAlign.center,
      style: Theme.of(context)
          .textTheme
          .bodyMedium
          ?.copyWith(color: t.textMuted, fontSize: 13),
    );
  }
}

/// Huy hiệu app: icon bàn phím trên nền màu nhấn.
class _AppBadge extends StatelessWidget {
  const _AppBadge();

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(8),
        decoration: surface(AppColors.accent),
        child: const Icon(Iconsax.keyboard, color: AppColors.onAccent, size: 20),
      );
}

/// Cách nhập danh sách cặp tự-sửa khi máy đã có sẵn cặp: gộp thêm hay ghi đè.
enum _ImportMode { merge, replace }

/// Tên tính năng ĐANG BẬT khác `feature` đã giữ tổ hợp `hk`, hoặc null nếu trống.
/// Tính năng tắt thì phím tắt không chạy (Swift cũng bỏ qua), nên không giữ chỗ —
/// vd AI tắt sẵn mà vẫn giữ ⌃⇧G.
String? hotkeyConflict(BowSettings s, String feature, Hotkey hk) {
  final taken = <String, Hotkey>{
    'bật/tắt bộ gõ': s.hotkey,
    if (s.clipboardHistoryEnabled) 'lịch sử clipboard': s.clipboardHistoryHotkey,
    if (s.screenshotEnabled) 'chụp màn hình': s.screenshotHotkey,
    if (s.textTransformEnabled) 'biến đổi chữ': s.textTransformHotkey,
    if (s.symbolPickerEnabled) 'bảng ký tự': s.symbolPickerHotkey,
    if (s.stickerPickerEnabled) 'bảng sticker': s.stickerPickerHotkey,
    if (s.countSelectionEnabled) 'đếm từ & ký tự': s.countSelectionHotkey,
    if (s.aiEnabled) 'trợ lý AI': s.aiHotkey,
  };
  for (final e in taken.entries) {
    if (e.key != feature &&
        e.value.keyCode == hk.keyCode &&
        setEquals(e.value.modifiers, hk.modifiers)) {
      return e.key;
    }
  }
  return null;
}

/// Thêm (`originalKey` null) hoặc thay mục có khoá `originalKey` bằng `item`, bỏ
/// mục KHÁC trùng khoá. Tìm theo KHOÁ chứ không theo chỉ số: danh sách có thể đổi
/// trong lúc dialog mở (nạp lại khi bộ gõ ghi file). Gỡ mục đang sửa TRƯỚC rồi mới
/// lọc trùng: lọc trước sẽ dịch chỉ số và ghi đè nhầm mục bên cạnh.
List<T> upsertByKey<T>(List<T> list, String? originalKey, T item, String Function(T) key) {
  final next = [...list];
  final at = originalKey == null ? -1 : next.indexWhere((e) => key(e) == originalKey);
  if (at >= 0) next.removeAt(at);
  next.removeWhere((e) => key(e) == key(item));
  next.insert(at < 0 ? next.length : at.clamp(0, next.length), item);
  return next;
}
