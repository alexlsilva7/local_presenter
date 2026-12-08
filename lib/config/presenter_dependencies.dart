import 'dart:io';

import 'package:auto_injector/auto_injector.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/repositories/presentation/presentation_repository.dart';
import '../data/repositories/presentation/presentation_repository_impl.dart';
import '../data/repositories/sharing/sharing_repository.dart';
import '../data/repositories/sharing/sharing_repository_impl.dart';
import '../data/repositories/settings/laser_preferences.dart';
import '../data/repositories/settings/appearance_settings.dart';
import '../data/repositories/settings/audience_navigation_preferences.dart';
import '../data/repositories/settings/audience_download_preference.dart';
import '../data/repositories/settings/invitation_monitor_preference.dart';
import '../data/repositories/settings/recent_presentations.dart';
import '../data/repositories/projection/projection_repository.dart';
import '../data/repositories/projection/projection_repository_impl.dart';
import '../data/services/clipboard/clipboard_image_service.dart';
import '../data/services/projection/projection_window_service.dart';
import '../data/services/projection/desktop_projection_window_service.dart';
import '../data/services/import/slide_import_service.dart';
import '../data/services/invitation/invitation_window_service.dart';
import '../data/services/import/libreoffice_service.dart';
import '../data/services/import/image_slide_importer.dart';
import '../data/services/import/pdf_slide_importer.dart';
import '../data/services/import/pptx_slide_importer.dart';
import '../data/services/network/network_service.dart';
import '../data/services/server/lan_server_service.dart';
import '../ui/presenter/presenter_view_model.dart';

final presenterInjector = AutoInjector();
void setupPresenterDependencies({
  required AppearanceSettings appearance,
  RecentPresentations? recentPresentations,
  InvitationMonitorPreference? invitationMonitorPreference,
}) {
  presenterInjector.addLazySingleton<LibreOfficeService>(
    () => LibreOfficeService(
      profileDirectoryProvider: () async {
        final cache = await getApplicationCacheDirectory();
        return Directory(p.join(cache.path, libreOfficeProfileNamespace));
      },
    ),
  );
  presenterInjector.addLazySingleton<PdfSlideImporter>(PdfSlideImporter.new);
  presenterInjector.addLazySingleton<ImageSlideImporter>(
    ImageSlideImporter.new,
  );
  presenterInjector.addLazySingleton<PptxSlideImporter>(
    () => PptxSlideImporter(
      converter: presenterInjector.get<LibreOfficeService>(),
      pdfImporter: presenterInjector.get<PdfSlideImporter>(),
    ),
  );
  presenterInjector.addLazySingleton<SlideImportService>(
    () => SlideImportService(
      pdfImporter: presenterInjector.get<PdfSlideImporter>(),
      imageImporter: presenterInjector.get<ImageSlideImporter>(),
      pptxImporter: presenterInjector.get<PptxSlideImporter>(),
    ),
  );
  presenterInjector.addLazySingleton<PresentationRepository>(
    () =>
        PresentationRepositoryImpl(presenterInjector.get<SlideImportService>()),
  );
  presenterInjector.addLazySingleton<NetworkService>(NetworkService.new);
  presenterInjector.addLazySingleton<LaserPreferences>(
    FileLaserPreferences.new,
  );
  presenterInjector.addLazySingleton<RecentPresentations>(
    () => recentPresentations ?? FileRecentPresentations(),
  );
  presenterInjector.addLazySingleton<LanServerService>(
    () => LanServerService(
      presenterInjector.get<PresentationRepository>(),
      appearance: appearance,
    ),
  );
  presenterInjector.addLazySingleton<SharingRepository>(
    () => SharingRepositoryImpl(
      presenterInjector.get<LanServerService>(),
      presenterInjector.get<NetworkService>(),
    ),
  );
  presenterInjector.addLazySingleton<InvitationWindowService>(
    () => InvitationWindowService(
      invitationMonitorPreference ?? InvitationMonitorPreference(),
      appearance: appearance,
    ),
  );
  presenterInjector.addLazySingleton<ClipboardImageService>(
    Win32ClipboardImageService.new,
  );
  presenterInjector.addLazySingleton<AudienceDownloadPreference>(
    AudienceDownloadPreference.new,
  );
  presenterInjector.addLazySingleton<PresenterViewModel>(
    () => PresenterViewModel(
      presenterInjector.get<PresentationRepository>(),
      presenterInjector.get<SharingRepository>(),
      presenterInjector.get<ProjectionRepository>(),
      laserPreferences: presenterInjector.get<LaserPreferences>(),
      audiencePreferences: AudienceNavigationPreferences(),
      audienceDownloadPreference:
          presenterInjector.get<AudienceDownloadPreference>(),
      clipboardImageService: presenterInjector.get<ClipboardImageService>(),
      recentPresentations: presenterInjector.get<RecentPresentations>(),
      invitationWindow: presenterInjector.get<InvitationWindowService>(),
      appearance: appearance,
    ),
  );
  presenterInjector.addLazySingleton<ProjectionWindowService>(
    DesktopProjectionWindowService.new,
  );
  presenterInjector.addLazySingleton<ProjectionRepository>(
    () => ProjectionRepositoryImpl(
      presenterInjector.get<PresentationRepository>(),
      presenterInjector.get<ProjectionWindowService>(),
      appearance: appearance,
    ),
  );
  presenterInjector.commit();
}
