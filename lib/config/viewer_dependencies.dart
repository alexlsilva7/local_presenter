import 'package:auto_injector/auto_injector.dart';

import '../data/repositories/viewer/viewer_repository.dart';
import '../data/repositories/viewer/viewer_repository_impl.dart';
import '../data/services/viewer/viewer_connection_service.dart';
import '../ui/viewer/viewer_view_model.dart';

final viewerInjector = AutoInjector();
void setupViewerDependencies(Uri origin) {
  viewerInjector.addLazySingleton<ViewerConnectionService>(
    () => ViewerConnectionService(origin),
  );
  viewerInjector.addLazySingleton<ViewerRepository>(
    () => ViewerRepositoryImpl(viewerInjector.get<ViewerConnectionService>()),
  );
  viewerInjector.addLazySingleton<ViewerViewModel>(
    () => ViewerViewModel(viewerInjector.get<ViewerRepository>()),
  );
  viewerInjector.commit();
}
