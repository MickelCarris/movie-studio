import 'package:material_ui/material_ui.dart';
import 'model_stage_viewer_stub.dart'
    if (dart.library.ui_web) 'model_stage_viewer_web.dart';

export 'model_stage_viewer_stub.dart'
    if (dart.library.ui_web) 'model_stage_viewer_web.dart'
    show buildModelViewer;

/// Shows a rotatable glTF/GLB model on web; falls back to [fallback] elsewhere.
///
/// [assetPath] must be a Flutter asset path, e.g. 'assets/models/zara.glb'.
class ModelStageViewer extends StatelessWidget {
  const ModelStageViewer({
    super.key,
    required this.assetPath,
    required this.fallback,
  });

  final String assetPath;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final viewId = 'model-stage-${assetPath.hashCode}';
    final viewer = buildModelViewer(assetPath, viewId);
    return viewer ?? fallback;
  }
}
