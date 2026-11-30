import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../services/orphan_photo_sweeper.dart';

final orphanPhotoSweeperProvider = Provider<OrphanPhotoSweeper>((ref) {
  return OrphanPhotoSweeper.shared;
});
