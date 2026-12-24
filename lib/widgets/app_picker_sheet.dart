import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';
import 'bouncing_pressable.dart';
import 'key_shift_home.dart';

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
// App Picker Sheet — v2 dark sheet (olive selection, lime accents)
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
      barrierColor: Colors.black.withValues(alpha: 0.55),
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
    final q = _query.trim().toLowerCase();
    final filtered = q.isEmpty
        ? widget.apps
        : widget.apps.where((a) {
            return a.appName.toLowerCase().contains(q) ||
                a.packageName.toLowerCase().contains(q);
          }).toList();
    final media = MediaQuery.of(context);

    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Container(
        height: media.size.height * 0.88,
        decoration: const BoxDecoration(
          color: KeyShiftColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: Column(
          children: [
            // ── Grab handle ─────────────────────────────────────────────
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: KeyShiftColors.handle,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),

            // ── Header ──────────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 12, 0),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Choose app',
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.5,
                            color: KeyShiftColors.white,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${widget.apps.length} apps installed',
                          style: const TextStyle(
                            fontSize: 13,
                            color: KeyShiftColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                  BouncingPressable(
                    scaleTarget: 0.9,
                    onTap: () => Navigator.pop(context),
                    borderRadius: BorderRadius.circular(20),
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.close_rounded,
                          color: KeyShiftColors.mutedLight, size: 26),
                    ),
                  ),
                ],
              ),
            ),

            // ── Search pill ─────────────────────────────────────────────
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
              child: Container(
                height: 46,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                decoration: BoxDecoration(
                  color: KeyShiftColors.surfaceElevated,
                  borderRadius: BorderRadius.circular(23),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.search_rounded,
                        color: KeyShiftColors.muted, size: 21),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _searchCtrl,
                        style: const TextStyle(
                            color: KeyShiftColors.white, fontSize: 16),
                        cursorColor: KeyShiftColors.lime,
                        decoration: InputDecoration(
                          hintText: 'Search apps',
                          hintStyle: const TextStyle(
                              color: KeyShiftColors.muted, fontSize: 16),
                          border: InputBorder.none,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          suffixIcon: _query.isNotEmpty
                              ? GestureDetector(
                                  onTap: () {
                                    _searchCtrl.clear();
                                    setState(() => _query = '');
                                  },
                                  child: const Icon(Icons.cancel_rounded,
                                      color: KeyShiftColors.muted, size: 18),
                                )
                              : null,
                        ),
                        onChanged: (v) => setState(() => _query = v),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // ── App list ────────────────────────────────────────────────
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        q.isEmpty ? 'No apps found' : 'No results for "$_query"',
                        style: const TextStyle(
                            fontSize: 15, color: KeyShiftColors.muted),
                      ),
                    )
                  : ListView.builder(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final app = filtered[i];
                        final selected =
                            app.packageName == widget.currentlySelectedPackage;
                        return BouncingPressable(
                          scaleTarget: 0.98,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            Navigator.pop(context, app);
                          },
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            height: 58,
                            margin: const EdgeInsets.symmetric(vertical: 2),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: selected
                                  ? KeyShiftColors.olive
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(12),
                                  child: SizedBox(
                                    width: 40,
                                    height: 40,
                                    child: app.icon != null
                                        ? Image.memory(app.icon!,
                                            fit: BoxFit.cover)
                                        : Container(
                                            color: KeyShiftColors
                                                .surfaceElevated,
                                            child: Icon(
                                              Icons.android_rounded,
                                              color: selected
                                                  ? KeyShiftColors.lime
                                                  : KeyShiftColors.muted,
                                              size: 24,
                                            ),
                                          ),
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        app.appName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 16.5,
                                          fontWeight: selected
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: KeyShiftColors.white,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        app.packageName,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12,
                                          color: KeyShiftColors.muted,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (selected)
                                  const Padding(
                                    padding: EdgeInsets.only(right: 6),
                                    child: Icon(Icons.check_rounded,
                                        size: 22, color: KeyShiftColors.lime),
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
      ),
    );
  }
}
