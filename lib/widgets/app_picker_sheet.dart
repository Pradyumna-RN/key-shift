import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'bouncing_pressable.dart';

// ─────────────────────────────────────────────────────────────────────────────
// App model (passed from app_picker_sheet host)
// ─────────────────────────────────────────────────────────────────────────────

class InstalledAppItem {
  final String packageName;
  final String appName;
  final Uint8List? icon;

  const InstalledAppItem({
    required this.packageName,
    required this.appName,
    this.icon,
  });
}

// ─────────────────────────────────────────────────────────────────────────────
// App Picker Sheet — iOS Files / Shortcuts style modal sheet
// ─────────────────────────────────────────────────────────────────────────────

class AppPickerSheet extends StatefulWidget {
  final List<InstalledAppItem> apps;
  final String? currentlySelectedPackage;

  const AppPickerSheet({
    super.key,
    required this.apps,
    this.currentlySelectedPackage,
  });

  static Future<InstalledAppItem?> show(
    BuildContext context, {
    required List<InstalledAppItem> apps,
    String? currentlySelectedPackage,
  }) {
    HapticFeedback.mediumImpact();
    return showModalBottomSheet<InstalledAppItem>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      // iOS drawer spring: response ~300ms, critically damped
      transitionAnimationController: AnimationController(
        vsync: Navigator.of(context),
        duration: AppTheme.durationModal,
        reverseDuration: AppTheme.durationFast,
      ),
      builder: (ctx) => AppPickerSheet(
        apps: apps,
        currentlySelectedPackage: currentlySelectedPackage,
      ),
    );
  }

  @override
  State<AppPickerSheet> createState() => _AppPickerSheetState();
}

class _AppPickerSheetState extends State<AppPickerSheet> {
  final _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppTheme.darkSurface : AppTheme.lightSurface;
    final sep = isDark ? AppTheme.darkSeparator : AppTheme.lightSeparator;

    final filtered = _query.isEmpty
        ? widget.apps
        : widget.apps.where((a) {
            final q = _query.toLowerCase();
            return a.appName.toLowerCase().contains(q) ||
                a.packageName.toLowerCase().contains(q);
          }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
      ),
      child: Column(
        children: [
          // ── Grab handle ─────────────────────────────────────────────────
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 8, bottom: 4),
              width: 36,
              height: 5,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF48484A) : const Color(0xFFD1D1D6),
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
          ),

          // ── Header: title + close ────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 16, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Select App', style: AppTheme.headline(isDark)),
                      const SizedBox(height: 2),
                      Text(
                        '${widget.apps.length} apps installed',
                        style: AppTheme.footnote(isDark),
                      ),
                    ],
                  ),
                ),
                BouncingPressable(
                  scaleTarget: 0.90,
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppTheme.darkSurfaceElevated
                          : AppTheme.lightSurfaceElevated,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.close,
                      size: 16,
                      color: isDark
                          ? AppTheme.darkTextSecondary
                          : AppTheme.lightTextSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // ── iOS-style search field ───────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Container(
              height: 36,
              decoration: BoxDecoration(
                color: isDark ? AppTheme.darkSurfaceElevated : AppTheme.lightSurfaceElevated,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const SizedBox(width: 10),
                  Icon(
                    Icons.search,
                    size: 18,
                    color: isDark ? AppTheme.darkTextMuted : AppTheme.lightTextMuted,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      style: AppTheme.body(isDark).copyWith(fontSize: 15),
                      cursorColor: isDark ? AppTheme.primaryDark : AppTheme.primary,
                      decoration: InputDecoration(
                        hintText: 'Search',
                        hintStyle: AppTheme.body(isDark).copyWith(
                          fontSize: 15,
                          color: isDark ? AppTheme.darkTextMuted : AppTheme.lightTextMuted,
                        ),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                        suffixIcon: _query.isNotEmpty
                            ? GestureDetector(
                                onTap: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                                child: Icon(
                                  Icons.cancel,
                                  size: 16,
                                  color: isDark
                                      ? AppTheme.darkTextMuted
                                      : AppTheme.lightTextMuted,
                                ),
                              )
                            : null,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 10),
                ],
              ),
            ),
          ),

          Divider(color: sep, height: 0.5, thickness: 0.5),

          // ── App list ─────────────────────────────────────────────────────
          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No results for "$_query"',
                      style: AppTheme.footnote(isDark),
                    ),
                  )
                : ListView.separated(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: filtered.length,
                    separatorBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.only(left: 72),
                      child: Divider(color: sep, height: 0.5, thickness: 0.5),
                    ),
                    itemBuilder: (_, i) {
                      final app = filtered[i];
                      final selected =
                          app.packageName == widget.currentlySelectedPackage;

                      return BouncingPressable(
                        scaleTarget: 0.985,
                        onTap: () {
                          HapticFeedback.selectionClick();
                          Navigator.pop(context, app);
                        },
                        child: Container(
                          color: selected
                              ? (isDark ? AppTheme.primaryDark : AppTheme.primary)
                                  .withValues(alpha: 0.08)
                              : Colors.transparent,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 10,
                          ),
                          child: Row(
                            children: [
                              // iOS-style rounded square icon
                              ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(
                                  width: 44,
                                  height: 44,
                                  child: app.icon != null
                                      ? Image.memory(app.icon!, fit: BoxFit.cover)
                                      : Container(
                                          color: isDark
                                              ? AppTheme.darkSurfaceElevated
                                              : AppTheme.lightSurfaceElevated,
                                          child: Icon(
                                            Icons.android,
                                            color: isDark
                                                ? AppTheme.darkTextMuted
                                                : AppTheme.lightTextMuted,
                                            size: 26,
                                          ),
                                        ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      app.appName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.body(isDark).copyWith(
                                        fontWeight: FontWeight.w500,
                                        color: selected
                                            ? (isDark
                                                ? AppTheme.primaryDark
                                                : AppTheme.primary)
                                            : (isDark
                                                ? AppTheme.darkTextPrimary
                                                : AppTheme.lightTextPrimary),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      app.packageName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTheme.caption1(isDark),
                                    ),
                                  ],
                                ),
                              ),
                              if (selected)
                                Icon(
                                  Icons.check,
                                  size: 20,
                                  color: isDark ? AppTheme.primaryDark : AppTheme.primary,
                                ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
