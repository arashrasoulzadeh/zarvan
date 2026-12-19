// Keep the legacy SDK import for Flutter versions before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

/// The engine build this game was compiled against, injected at build time
/// with `--dart-define=ZARVAN_COMMIT=<git describe>` (`zarvan build-release`
/// does it for you). Empty when the build did not pass one, which the
/// splash shows as `dev`.
const String kEngineCommit = String.fromEnvironment('ZARVAN_COMMIT');

/// How far the initial scene's load has got, for the splash screen.
///
/// The runner reports stages as it loads (`GameRunner` owns the numbers);
/// a game never has to. Fractions only move forward so a late, slow stage
/// cannot make the bar jump back.
class LoadingProgress extends ChangeNotifier {
  double _fraction = 0;
  String _label = '';

  /// Loaded share in `0.0..1.0`.
  double get fraction => _fraction;

  /// Short human text for the current stage, e.g. `Loading assets`.
  String get label => _label;

  /// Records a stage. [fraction] is clamped and never lowers the bar.
  void report(double fraction, String label) {
    final next = fraction.clamp(0.0, 1.0);
    if (next < _fraction) return;
    _fraction = next;
    _label = label;
    notifyListeners();
  }
}

/// What the splash screen shows. Every field has an engine default, so a
/// game only sets what it wants to change: usually [logo] and [title].
@immutable
class SplashConfig {
  /// The logo. Null shows the bundled ZARVAN logo.
  final ImageProvider? logo;

  /// Full-screen artwork behind the splash content. Null uses
  /// [backgroundColor] as a solid fill.
  final ImageProvider? backgroundImage;

  /// How [backgroundImage] fills the available viewport.
  final BoxFit backgroundFit;

  /// Alignment for the logo, title and progress group in the space above the
  /// engine footer. Use `Alignment.bottomCenter` when artwork reserves a
  /// clear area at the bottom for loading UI.
  final AlignmentGeometry contentAlignment;

  /// Logo edge length in logical pixels (the logo is square-fitted).
  final double logoSize;

  /// Game name under the logo. Null shows nothing.
  final String? title;

  /// Splash background. Null uses `GameConfig.backgroundColor`.
  final Color? backgroundColor;

  /// Progress bar and label accent colour.
  final Color accentColor;

  /// Empty progress-track colour. Defaults to a subtle white tint.
  final Color progressTrackColor;

  /// Progress-track thickness in logical pixels.
  final double progressBarHeight;

  /// Rounded corner radius of the progress track.
  final double progressBorderRadius;

  /// Whether to show the numeric percentage beside the current stage label.
  final bool showProgressPercent;

  /// Spacing between the logo, title and progress group.
  final double contentGap;

  /// Whether the footer credit also shows the engine commit this build used.
  /// The credit itself (the ZARVAN logo and name) is always shown: every game
  /// built on the engine says so.
  final bool showEngineVersion;

  /// Optional application version shown immediately below the loading bar.
  final String? versionLabel;

  /// Keeps the splash up at least this long, so a fast load does not flash
  /// it. Applies to the first scene only.
  final Duration minDuration;

  const SplashConfig({
    this.logo,
    this.backgroundImage,
    this.backgroundFit = BoxFit.cover,
    this.contentAlignment = Alignment.center,
    this.logoSize = 160,
    this.title,
    this.backgroundColor,
    this.accentColor = const Color(0xFFC8A66A),
    this.progressTrackColor = const Color(0x33FFFFFF),
    this.progressBarHeight = 6,
    this.progressBorderRadius = 4,
    this.showProgressPercent = false,
    this.contentGap = 20,
    this.showEngineVersion = true,
    this.versionLabel,
    this.minDuration = Duration.zero,
  });

  /// A splash described with plain `0xAARRGGBB` integers, a title and the
  /// bundled [logoAsset] path, so a
  /// game whose code never touches `dart:ui` can still brand its splash.
  factory SplashConfig.fromArgb({
    String? title,
    String? logoAsset,
    String? backgroundImageAsset,
    BoxFit backgroundFit = BoxFit.cover,
    AlignmentGeometry contentAlignment = Alignment.center,
    double logoSize = 160,
    int? backgroundArgb,
    int accentArgb = 0xFFC8A66A,
    int progressTrackArgb = 0x33FFFFFF,
    double progressBarHeight = 6,
    double progressBorderRadius = 4,
    bool showProgressPercent = false,
    double contentGap = 20,
    bool showEngineVersion = true,
    String? versionLabel,
    Duration minDuration = Duration.zero,
  }) => SplashConfig(
    logo: logoAsset == null ? null : AssetImage(logoAsset),
    backgroundImage: backgroundImageAsset == null
        ? null
        : AssetImage(backgroundImageAsset),
    backgroundFit: backgroundFit,
    contentAlignment: contentAlignment,
    logoSize: logoSize,
    title: title,
    backgroundColor: backgroundArgb == null ? null : Color(backgroundArgb),
    accentColor: Color(accentArgb),
    progressTrackColor: Color(progressTrackArgb),
    progressBarHeight: progressBarHeight,
    progressBorderRadius: progressBorderRadius,
    showProgressPercent: showProgressPercent,
    contentGap: contentGap,
    showEngineVersion: showEngineVersion,
    versionLabel: versionLabel,
    minDuration: minDuration,
  );
}

/// The loading screen every game gets by default: logo, optional title, a
/// progress bar fed by [LoadingProgress], and the engine commit at the
/// bottom. Replace the artwork through [SplashConfig]; override
/// `Game.buildLoadingScreen` to replace the whole screen.
class SplashScreen extends StatelessWidget {
  final SplashConfig config;
  final LoadingProgress progress;

  /// Text for the footer; defaults to `ZARVAN engine · <commit>`.
  final String? footer;

  const SplashScreen({
    super.key,
    required this.config,
    required this.progress,
    this.footer,
  });

  static const _logoAsset = AssetImage(
    'assets/branding/zarvan_logo.png',
    package: 'zarvan_flutter',
  );

  /// Footer text for [commit] (`dev` when empty).
  static String footerFor(String commit) =>
      'ZARVAN engine · ${commit.isEmpty ? 'dev' : commit}';

  /// The credit without a commit, for builds that hide the version.
  static const creditOnly = 'ZARVAN engine';

  @override
  Widget build(BuildContext context) {
    final text = const TextStyle(
      color: Color(0xFFD8D2C4),
      fontSize: 13,
      decoration: TextDecoration.none,
      fontWeight: FontWeight.normal,
    );
    final background = config.backgroundColor ?? const Color(0xFF101216);
    return Stack(
      fit: StackFit.expand,
      children: [
        if (config.backgroundImage case final image?)
          Image(
            image: image,
            fit: config.backgroundFit,
            errorBuilder: (_, _, _) => ColoredBox(color: background),
          )
        else
          ColoredBox(color: background),
        SafeArea(
          child: Column(
            children: [
              Expanded(
                child: Align(
                  alignment: config.contentAlignment,
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 320),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Image(
                          image: config.logo ?? _logoAsset,
                          width: config.logoSize,
                          height: config.logoSize,
                          fit: BoxFit.contain,
                          errorBuilder: (_, _, _) =>
                              SizedBox(height: config.logoSize),
                        ),
                        if (config.title != null) ...[
                          SizedBox(height: config.contentGap),
                          Text(
                            config.title!,
                            textAlign: TextAlign.center,
                            style: text.copyWith(
                              fontSize: 22,
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                        SizedBox(height: config.contentGap),
                        ListenableBuilder(
                          listenable: progress,
                          builder: (_, _) => Column(
                            children: [
                              if (progress.label.isNotEmpty ||
                                  config.showProgressPercent)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 8),
                                  child: Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          progress.label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: text,
                                        ),
                                      ),
                                      if (config.showProgressPercent) ...[
                                        const SizedBox(width: 12),
                                        Text(
                                          '${(progress.fraction * 100).round()}%',
                                          style: text.copyWith(
                                            color: config.accentColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(
                                  config.progressBorderRadius,
                                ),
                                child: LinearProgressIndicator(
                                  value: progress.fraction,
                                  minHeight: config.progressBarHeight,
                                  color: config.accentColor,
                                  backgroundColor: config.progressTrackColor,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (config.versionLabel case final versionLabel?) ...[
                          const SizedBox(height: 8),
                          Text(
                            versionLabel,
                            textAlign: TextAlign.center,
                            style: text.copyWith(
                              fontSize: 11,
                              color: config.accentColor,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Image(image: _logoAsset, width: 18, height: 18),
                    const SizedBox(width: 8),
                    Text(
                      footer ??
                          (config.showEngineVersion
                              ? footerFor(kEngineCommit)
                              : creditOnly),
                      style: text.copyWith(
                        fontSize: 11,
                        color: config.accentColor,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
