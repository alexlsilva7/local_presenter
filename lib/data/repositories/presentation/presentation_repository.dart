import 'package:flutter/foundation.dart';
import 'package:result_dart/result_dart.dart';

import '../../../domain/entities/presentation.dart';
import '../../../domain/entities/audience_navigation.dart';
import '../../../domain/entities/laser.dart';
import '../../../domain/entities/pptx_import.dart';
import '../../../domain/entities/slide_annotation.dart';

import 'classroom_tools.dart';
import 'presentation_annotations.dart';

abstract interface class PresentationRepository implements Listenable {
  PresentationSnapshot get snapshot;
  PresentationSnapshot get audienceSnapshot;
  PresentationAnnotations get annotations;
  ClassroomTools get classroom;
  ValueListenable<LaserMark?> get laser;
  void setLaser(
    LaserPoint? point, {
    LaserAppearance appearance = defaultLaserAppearance,
    bool tracing = false,
  });
  AsyncResult<List<String>> chooseFiles();
  AsyncResult<Presentation> importFiles(
    List<String> paths,
    void Function(ImportProgress) progress, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
    bool presentLocally = false,
  });
  AsyncResult<Presentation> loadDemo(
    void Function(ImportProgress) progress, {
    bool presentLocally = false,
  });
  void startWhiteboard({bool presentLocally = true});
  void cancelImport();
  void selectSlide(int index);
  void next();
  void previous();
  void reorder(int from, int to);
  void waitForStart();
  void setNavigation(AudienceNavigation navigation);
  void setAllowSlideDownload(bool allow);
  void start();
  void shareCurrentPosition();
  void returnToLocal();
  void toggleBlack();
  void toggleWhiteboard();
  void addWhiteboardPage();
  void selectWhiteboardPage(int page);
  void nextWhiteboardPage();
  void previousWhiteboardPage();
  ({SlideFrame? image, WhiteboardImagePlacement placement})
  whiteboardPageContent(int page);
  bool get hasWhiteboardImages;
  void setWhiteboardBackground(WhiteboardBackground background);
  Future<void> pasteImageToWhiteboard(Uint8List bytes);
  void setWhiteboardImagePlacement(WhiteboardImagePlacement placement);
  void clearWhiteboardImage();
  void toggleSlideHidden(int index);
  Future<void> insertBlankSlide(int afterIndex);
  Future<void> insertPastedSlide(Uint8List bytes, {int? afterIndex});
  void removeSlide(int index);
  void setKeepAnnotationsAcrossSteps(bool value);
  void end();
  Future<void> close();
}
