import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/llm_channel.dart';
import 'services/model_manager.dart';
import 'services/proofreading_engine.dart';
import 'theme/app_theme.dart';
import 'widgets/diff_view.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const CorrectifyApp());
}

class CorrectifyApp extends StatelessWidget {
  const CorrectifyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Correctify',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  final TextEditingController _inputController = TextEditingController();
  CorrectionMode _selectedMode = CorrectionMode.grammar;

  bool _isProcessing = false;
  bool _preferOnDeviceLlm = true;
  bool _isModelReady = false;
  bool _isLiveAssistantEnabled = false;
  bool _isDownloading = false;
  double _downloadProgress = 0.0;
  String? _statusMessage;

  IncomingPayload? _incomingPayload;
  ProofreadResult? _lastResult;
  bool _showDiff = true;
  Timer? _debounceTimer;
  int _liveIssueCount = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _checkInitialPayload();
    _checkModelStatus();
    _checkAccessibilityStatus();
  }

  @override
  void dispose() {
    _debounceTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    _inputController.dispose();
    super.dispose();
  }

  void _onInputChanged(String value) {
    _debounceTimer?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _liveIssueCount = 0;
        _lastResult = null;
      });
      return;
    }
    setState(() {});
    _debounceTimer = Timer(const Duration(milliseconds: 350), () {
      if (!mounted) return;
      final syncRes = ProofreadingEngine.checkSync(
        text: trimmed,
        mode: _selectedMode,
      );
      final count = ProofreadingEngine.countChanges(trimmed, syncRes.correctedText);
      setState(() {
        _liveIssueCount = count;
        if (!_isModelReady || !_preferOnDeviceLlm) {
          _lastResult = syncRes;
        }
      });
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkAccessibilityStatus();
    }
  }

  Future<void> _checkAccessibilityStatus() async {
    final enabled = await LlmChannel.isAccessibilityEnabled();
    if (!mounted) return;
    setState(() {
      _isLiveAssistantEnabled = enabled;
    });
  }

  Future<void> _checkInitialPayload() async {
    final payload = await LlmChannel.getIncomingText();
    if (payload.text != null && payload.text!.isNotEmpty) {
      setState(() {
        _incomingPayload = payload;
        _inputController.text = payload.text!;
      });
      _executeCorrection();
    }
  }

  Future<void> _checkModelStatus() async {
    final exists = await ModelManager.isModelDownloaded();
    if (!mounted) return;
    setState(() {
      _isModelReady = exists;
    });

    if (exists) {
      try {
        final path = await ModelManager.getModelPath();
        await LlmChannel.initModel(path);
      } catch (_) {
        // Fallback to instant rules engine silently
      }
    }
  }

  Future<void> _startDownloadModel() async {
    setState(() {
      _isDownloading = true;
      _downloadProgress = 0.0;
      _statusMessage = 'Downloading Qwen 2.5 (0.5B) on-device model...';
    });

    try {
      await for (final progress in ModelManager.downloadModel()) {
        if (!mounted) return;
        setState(() {
          _downloadProgress = progress;
        });
      }

      final path = await ModelManager.getModelPath();
      await LlmChannel.initModel(path);

      if (!mounted) return;
      HapticFeedback.lightImpact();
      setState(() {
        _isDownloading = false;
        _isModelReady = true;
        _statusMessage = 'Model ready for on-device inference';
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDownloading = false;
        _statusMessage = 'Download failed: $e';
      });
    }
  }

  Future<void> _executeCorrection() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    setState(() {
      _isProcessing = true;
    });

    try {
      final res = await ProofreadingEngine.correctText(
        text: text,
        mode: _selectedMode,
        preferOnDeviceLlm: _preferOnDeviceLlm && _isModelReady,
      );

      if (!mounted) return;
      HapticFeedback.selectionClick();
      setState(() {
        _lastResult = res;
        _liveIssueCount = ProofreadingEngine.countChanges(text, res.correctedText);
        _isProcessing = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isProcessing = false;
        _statusMessage = 'Error during correction: $e';
      });
    }
  }

  Future<void> _handlePrimaryAction() async {
    if (_lastResult == null) return;
    HapticFeedback.lightImpact();

    if (_incomingPayload != null && _incomingPayload!.canReplaceInPlace) {
      await LlmChannel.finishWithReplacement(_lastResult!.correctedText);
    } else {
      await Clipboard.setData(ClipboardData(text: _lastResult!.correctedText));
      if (!mounted) return;
      final c = AppTheme.colorsOf(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Copied to clipboard',
            style: TextStyle(color: c.textPrimary, fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: c.surfaceElevated,
          behavior: SnackBarBehavior.floating,
          elevation: 0,
          shape: AppTheme.squircle(12, side: BorderSide(color: c.border)),
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppTheme.colorsOf(context);
    final isContextMenu = _incomingPayload?.isProcessText ?? false;

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 16, 4),
                child: _buildHeader(c, isContextMenu),
              ),
            ),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  if (_isDownloading) _buildDownloadBanner(c),
                  if (!_isDownloading && _statusMessage != null) _buildStatusBanner(c),
                  _buildModeSelector(c),
                  const SizedBox(height: 16),
                  _buildInputCard(c),
                  const SizedBox(height: 16),
                  _buildCorrectButton(c),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 240),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      switchInCurve: Curves.easeOutCubic,
                      switchOutCurve: Curves.easeInCubic,
                      child: _lastResult != null
                          ? Padding(
                              key: ValueKey(_lastResult!.correctedText + _lastResult!.elapsed.inMicroseconds.toString()),
                              padding: const EdgeInsets.only(top: 20),
                              child: _buildResultCard(c),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ]),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(AppColors c, bool isContextMenu) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Correctify',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.9,
                      height: 1.1,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: ShapeDecoration(
                      color: _isModelReady ? c.accentSoft : c.surfaceElevated,
                      shape: StadiumBorder(
                        side: BorderSide(
                          color: _isModelReady ? c.accent.withAlpha(110) : c.border,
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: BoxDecoration(
                            color: _isModelReady ? c.accent : c.textMuted,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          _isModelReady ? 'LOCAL LLM' : 'OFFLINE',
                          style: TextStyle(
                            color: _isModelReady ? c.accent : c.textSecondary,
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.7,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                isContextMenu
                    ? 'Replacing selection in host app'
                    : 'Private on-device writing & tone studio',
                style: TextStyle(
                  color: c.textSecondary,
                  fontSize: 13,
                  height: 1.3,
                ),
              ),
            ],
          ),
        ),
        _TactilePress(
          onTap: () {
            HapticFeedback.selectionClick();
            _showSettingsSheet(context);
          },
          child: Container(
            width: 40,
            height: 40,
            decoration: ShapeDecoration(
              color: c.surface,
              shape: AppTheme.squircle(
                12,
                side: BorderSide(color: c.border, width: 1),
              ),
            ),
            child: Icon(Icons.tune_rounded, color: c.textSecondary, size: 20),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusBanner(AppColors c) {
    final isError = (_statusMessage ?? '').toLowerCase().contains('failed') ||
        (_statusMessage ?? '').toLowerCase().contains('error');
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: c.surface,
        shape: AppTheme.squircle(
          AppTheme.radiusControl,
          side: BorderSide(color: isError ? Colors.redAccent.withAlpha(120) : c.border),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _statusMessage ?? '',
                  style: TextStyle(
                    color: isError ? Colors.redAccent : c.textSecondary,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                icon: Icon(Icons.close_rounded, size: 16, color: c.textMuted),
                onPressed: () => setState(() => _statusMessage = null),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDownloadBanner(AppColors c) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: c.surface,
        shape: AppTheme.squircle(
          AppTheme.radiusControl,
          side: BorderSide(color: c.accent.withAlpha(90)),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      _statusMessage ?? 'Downloading model...',
                      style: TextStyle(
                        color: c.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_downloadProgress > 0)
                    Text(
                      '${(_downloadProgress * 100).toStringAsFixed(1)}%',
                      style: AppTheme.tabular.copyWith(
                        color: c.accent,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  minHeight: 5,
                  value: _downloadProgress > 0 ? _downloadProgress : null,
                  backgroundColor: c.surfaceElevated,
                  valueColor: AlwaysStoppedAnimation<Color>(c.accent),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModeSelector(AppColors c) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: CorrectionMode.values.length,
        separatorBuilder: (_, index) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final mode = CorrectionMode.values[index];
          final isSelected = mode == _selectedMode;
          return GestureDetector(
            onTap: () {
              if (!isSelected) {
                HapticFeedback.selectionClick();
                setState(() => _selectedMode = mode);
                if (_inputController.text.trim().isNotEmpty) {
                  _executeCorrection();
                }
              }
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 160),
              curve: Curves.easeOutCubic,
              padding: const EdgeInsets.symmetric(horizontal: 14),
              alignment: Alignment.center,
              decoration: ShapeDecoration(
                color: isSelected ? c.accentSoft : c.surface,
                shape: StadiumBorder(
                  side: BorderSide(
                    color: isSelected ? c.accent : c.border,
                    width: 1,
                  ),
                ),
              ),
              child: Text(
                mode.label,
                style: TextStyle(
                  color: isSelected ? c.accent : c.textSecondary,
                  fontSize: 12,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildInputCard(AppColors c) {
    final hasText = _inputController.text.isNotEmpty;

    return Material(
      color: c.surface,
      shape: AppTheme.squircle(
        AppTheme.radiusCard,
        side: BorderSide(color: c.border, width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: _inputController,
              maxLines: 7,
              minLines: 4,
              onChanged: _onInputChanged,
              style: TextStyle(
                color: c.textPrimary,
                fontSize: 15,
                height: 1.55,
              ),
              decoration: InputDecoration(
                hintText: 'Write or paste text to proofread...',
                hintStyle: TextStyle(color: c.textMuted, fontSize: 15),
                border: InputBorder.none,
                contentPadding: EdgeInsets.zero,
              ),
            ),
            const SizedBox(height: 12),
            Divider(height: 1, thickness: 1, color: c.border.withAlpha(120)),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Text(
                      '${_inputController.text.length} chars',
                      style: AppTheme.tabular.copyWith(
                        color: c.textMuted,
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    if (hasText) ...[
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: ShapeDecoration(
                          color: _liveIssueCount > 0 ? c.diffRemovedBg : c.accentSoft,
                          shape: const StadiumBorder(),
                        ),
                        child: Text(
                          _liveIssueCount > 0
                              ? '$_liveIssueCount ${_liveIssueCount == 1 ? 'fix' : 'fixes'}'
                              : 'Clean',
                          style: AppTheme.tabular.copyWith(
                            color: _liveIssueCount > 0 ? c.diffRemovedText : c.accent,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                Row(
                  children: [
                    if (hasText)
                      _buildToolbarAction(
                        c,
                        label: 'Clear',
                        onTap: () {
                          HapticFeedback.lightImpact();
                          _debounceTimer?.cancel();
                          setState(() {
                            _inputController.clear();
                            _lastResult = null;
                            _liveIssueCount = 0;
                          });
                        },
                      )
                    else
                      _buildToolbarAction(
                        c,
                        label: 'Try Sample',
                        onTap: () {
                          HapticFeedback.lightImpact();
                          setState(() {
                            _inputController.text =
                                'their going to loose the client due to the fact that we didnt recieve the email untill yesterday.';
                          });
                        },
                      ),
                    const SizedBox(width: 8),
                    _buildToolbarAction(
                      c,
                      label: 'Paste',
                      accented: true,
                      onTap: () async {
                        final data = await Clipboard.getData('text/plain');
                        if (data?.text != null && data!.text!.isNotEmpty) {
                          HapticFeedback.lightImpact();
                          setState(() {
                            _inputController.text = data.text!;
                          });
                          _executeCorrection();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildToolbarAction(
    AppColors c, {
    required String label,
    required VoidCallback onTap,
    bool accented = false,
  }) {
    return _TactilePress(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: ShapeDecoration(
          color: accented ? c.accentSoft : c.surfaceElevated,
          shape: AppTheme.squircle(8),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: accented ? c.accent : c.textSecondary,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Widget _buildCorrectButton(AppColors c) {
    final enabled = !_isProcessing && _inputController.text.trim().isNotEmpty;

    return _TactilePress(
      onTap: _isProcessing ? null : _executeCorrection,
      child: SizedBox(
        height: 50,
        child: Material(
          color: enabled || _isProcessing ? c.accent : c.surfaceElevated,
          shape: AppTheme.squircle(AppTheme.radiusCta),
          child: InkWell(
            onTap: _isProcessing ? null : _executeCorrection,
            customBorder: AppTheme.squircle(AppTheme.radiusCta),
            child: Center(
              child: _isProcessing
                  ? SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        valueColor: AlwaysStoppedAnimation<Color>(c.onAccent),
                      ),
                    )
                  : Text(
                      'Correct & Polish Text',
                      style: TextStyle(
                        color: enabled ? c.onAccent : c.textMuted,
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.1,
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildResultCard(AppColors c) {
    final result = _lastResult!;
    final canReplaceDirectly = _incomingPayload?.canReplaceInPlace ?? false;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: c.surface,
          shape: AppTheme.squircle(
            AppTheme.radiusCard,
            side: BorderSide(color: c.border, width: 1),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: ShapeDecoration(
                            color: c.accentSoft,
                            shape: const StadiumBorder(),
                          ),
                          child: Text(
                            result.usedOnDeviceLlm ? 'LOCAL LLM' : 'INSTANT RULES',
                            style: TextStyle(
                              color: c.accent,
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${result.elapsed.inMilliseconds} ms',
                          style: AppTheme.tabular.copyWith(
                            color: c.textMuted,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                    GestureDetector(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        setState(() => _showDiff = !_showDiff);
                      },
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Row(
                          children: [
                            Icon(
                              _showDiff ? Icons.visibility_off_outlined : Icons.compare_arrows_rounded,
                              size: 14,
                              color: c.textSecondary,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              _showDiff ? 'Hide Diff' : 'Show Diff',
                              style: TextStyle(
                                color: c.textSecondary,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SelectableText(
                  result.correctedText,
                  style: TextStyle(
                    color: c.textPrimary,
                    fontSize: 15,
                    height: 1.6,
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_showDiff) ...[
          const SizedBox(height: 12),
          DiffView(
            original: result.originalText,
            corrected: result.correctedText,
          ),
        ],
        const SizedBox(height: 14),
        _TactilePress(
          onTap: _handlePrimaryAction,
          child: SizedBox(
            height: 48,
            child: Material(
              color: canReplaceDirectly ? c.accent : c.surfaceElevated,
              shape: AppTheme.squircle(
                AppTheme.radiusCta,
                side: BorderSide(color: canReplaceDirectly ? Colors.transparent : c.border),
              ),
              child: InkWell(
                onTap: _handlePrimaryAction,
                customBorder: AppTheme.squircle(AppTheme.radiusCta),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      canReplaceDirectly ? Icons.check_circle_rounded : Icons.copy_rounded,
                      size: 18,
                      color: canReplaceDirectly ? c.onAccent : c.textPrimary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      canReplaceDirectly ? 'Replace in App' : 'Copy Corrected Text',
                      style: TextStyle(
                        color: canReplaceDirectly ? c.onAccent : c.textPrimary,
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _showSettingsSheet(BuildContext context) {
    final c = AppTheme.colorsOf(context);
    showModalBottomSheet(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      backgroundColor: c.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(
                        color: c.border,
                        borderRadius: BorderRadius.circular(999),
                      ),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'Settings',
                    style: TextStyle(
                      color: c.textPrimary,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '100% local, zero accounts, zero paywall.',
                    style: TextStyle(color: c.textSecondary, fontSize: 13),
                  ),
                  const SizedBox(height: 18),
                  Material(
                    color: c.surfaceElevated,
                    shape: AppTheme.squircle(
                      AppTheme.radiusControl,
                      side: BorderSide(color: c.border),
                    ),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Qwen 2.5 (0.5B int8)',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isModelReady ? 'Ready for offline inference' : 'Not downloaded (~521 MB)',
                                      style: TextStyle(
                                        color: _isModelReady ? c.accent : c.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (!_isModelReady)
                                _TactilePress(
                                  onTap: _isDownloading
                                      ? null
                                      : () {
                                          Navigator.pop(ctx);
                                          _startDownloadModel();
                                        },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                    decoration: ShapeDecoration(
                                      color: c.accent,
                                      shape: const StadiumBorder(),
                                    ),
                                    child: Text(
                                      'Download',
                                      style: TextStyle(
                                        color: c.onAccent,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                IconButton(
                                  icon: const Icon(Icons.delete_outline_rounded, color: Colors.redAccent, size: 20),
                                  onPressed: () async {
                                    HapticFeedback.lightImpact();
                                    await ModelManager.deleteModel();
                                    setSheetState(() => _isModelReady = false);
                                    setState(() => _isModelReady = false);
                                  },
                                ),
                            ],
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: c.border),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Live Floating Assistant',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontWeight: FontWeight.w600,
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _isLiveAssistantEnabled
                                          ? 'Active across WhatsApp, Gmail & other apps'
                                          : 'Tap-to-fix pill while typing in any app',
                                      style: TextStyle(
                                        color: _isLiveAssistantEnabled ? c.accent : c.textMuted,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              _TactilePress(
                                onTap: () async {
                                  HapticFeedback.selectionClick();
                                  Navigator.pop(ctx);
                                  await LlmChannel.openAccessibilitySettings();
                                },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                                  decoration: ShapeDecoration(
                                    color: _isLiveAssistantEnabled ? c.surface : c.accent,
                                    shape: StadiumBorder(
                                      side: BorderSide(
                                        color: _isLiveAssistantEnabled ? c.accent : Colors.transparent,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    _isLiveAssistantEnabled ? 'Active' : 'Enable',
                                    style: TextStyle(
                                      color: _isLiveAssistantEnabled ? c.accent : c.onAccent,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(height: 1, thickness: 1, color: c.border),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Prefer On-Device LLM',
                                      style: TextStyle(
                                        color: c.textPrimary,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Falls back to instant rules when model is absent.',
                                      style: TextStyle(color: c.textSecondary, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              Switch.adaptive(
                                value: _preferOnDeviceLlm,
                                activeTrackColor: c.accent,
                                onChanged: (val) {
                                  HapticFeedback.selectionClick();
                                  setSheetState(() => _preferOnDeviceLlm = val);
                                  setState(() => _preferOnDeviceLlm = val);
                                },
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _TactilePress extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;

  const _TactilePress({required this.child, this.onTap});

  @override
  State<_TactilePress> createState() => _TactilePressState();
}

class _TactilePressState extends State<_TactilePress> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 110),
        curve: Curves.easeOutCubic,
        child: widget.child,
      ),
    );
  }
}
