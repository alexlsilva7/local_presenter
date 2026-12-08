import 'dart:ui';

import 'classroom_tools.dart';
import 'laser.dart';
import 'slide_annotation.dart';
import 'presentation.dart';
import 'appearance_theme.dart';

class ProjectionMonitor {
  const ProjectionMonitor({
    required this.id,
    required this.name,
    required this.bounds,
    required this.scale,
    required this.isManager,
    this.resolution,
  });
  final String id;
  final String name;
  final Rect bounds;
  final double scale;
  final bool isManager;
  final Size? resolution;
  String get label =>
      '$name · ${(resolution?.width ?? bounds.width).round()} × ${(resolution?.height ?? bounds.height).round()}${isManager ? ' · Gerenciamento' : ''}';
}

class ProjectionSlide {
  const ProjectionSlide(this.path, this.width, this.height, this.title);
  factory ProjectionSlide.fromSlide(Slide slide) =>
      ProjectionSlide(slide.path, slide.width, slide.height, slide.title);
  factory ProjectionSlide.fromFrame(SlideFrame frame, String title) =>
      ProjectionSlide(frame.path, frame.width, frame.height, title);
  factory ProjectionSlide.fromJson(Map<Object?, Object?> json) =>
      ProjectionSlide(
        json['path'] as String,
        json['width'] as int,
        json['height'] as int,
        json['title'] as String,
      );
  final String path;
  final int width, height;
  final String title;
  Map<String, Object> toJson() => {
    'path': path,
    'width': width,
    'height': height,
    'title': title,
  };
}

enum ProjectionInvitationMode {
  off,
  corner,
  fullscreen;

  static ProjectionInvitationMode fromId(Object? value) =>
      values.where((mode) => mode.name == value).firstOrNull ??
      ProjectionInvitationMode.off;
}

/// Private desktop protocol. The public LAN snapshot intentionally has no paths.
class ProjectionSnapshot {
  const ProjectionSnapshot({
    required this.instance,
    required this.revision,
    required this.status,
    required this.isBlack,
    this.isWhiteboard = false,
    this.whiteboardPage = 0,
    this.whiteboardPageCount = 1,
    this.whiteboardBackground = WhiteboardBackground.plain,
    this.whiteboardImage,
    this.whiteboardImagePlacement = const WhiteboardImagePlacement(),
    this.current,
    this.neighbors = const [],
    this.slideIndex = 0,
    this.stepIndex = 0,
    this.laser,
    this.annotations = const [],
    ProjectionInvitationMode invitationMode = ProjectionInvitationMode.off,
    bool showInvitation = false,
    this.invitationUrl,
    this.appearance = AppearanceTheme.standard,
    this.timer,
    this.poll,
    this.projectedQuestion,
  }) : invitationMode =
           invitationMode == ProjectionInvitationMode.off && showInvitation
           ? ProjectionInvitationMode.corner
           : invitationMode;
  factory ProjectionSnapshot.fromPresentation(
    PresentationSnapshot snapshot, {
    LaserMark? laser,
    List<SlideAnnotation> annotations = const [],
    ProjectionInvitationMode invitationMode = ProjectionInvitationMode.off,
    bool showInvitation = false,
    String? invitationUrl,
    AppearanceTheme appearance = AppearanceTheme.standard,
    ActivityTimer? timer,
    QuickPoll? poll,
    AudienceQuestion? projectedQuestion,
  }) {
    final frame = snapshot.currentFrame;
    final resolvedMode =
        invitationMode == ProjectionInvitationMode.off && showInvitation
        ? ProjectionInvitationMode.corner
        : invitationMode;
    return ProjectionSnapshot(
      instance: snapshot.instance,
      revision: snapshot.revision,
      status: snapshot.status,
      isBlack: snapshot.isBlack,
      isWhiteboard: snapshot.isWhiteboard,
      whiteboardPage: snapshot.whiteboardPage,
      whiteboardPageCount: snapshot.whiteboardPageCount,
      whiteboardBackground: snapshot.whiteboardBackground,
      whiteboardImage: snapshot.whiteboardImage == null
          ? null
          : ProjectionSlide.fromFrame(snapshot.whiteboardImage!, ''),
      whiteboardImagePlacement: snapshot.whiteboardImagePlacement,
      laser: laser,
      annotations: annotations,
      invitationMode: snapshot.status == PresentationStatus.presenting
          ? resolvedMode
          : ProjectionInvitationMode.off,
      invitationUrl: invitationUrl,
      appearance: appearance,
      timer: timer,
      poll: poll,
      projectedQuestion: projectedQuestion,
      slideIndex: snapshot.slideIndex,
      stepIndex: snapshot.stepIndex,
      current:
          frame != null &&
              (frame.preparation == null || frame.preparation!.result != null)
          ? ProjectionSlide.fromFrame(frame, snapshot.currentSlide!.title)
          : null,
      neighbors: [
        for (final frame in snapshot.neighbors)
          if (frame.preparation == null || frame.preparation!.result == true)
            ProjectionSlide.fromFrame(frame, ''),
      ],
    );
  }
  factory ProjectionSnapshot.fromJson(Map<Object?, Object?> json) =>
      ProjectionSnapshot(
        instance: json['instance'] as String,
        revision: json['revision'] as int,
        status: PresentationStatus.values.byName(json['status'] as String),
        isBlack: json['isBlack'] as bool,
        isWhiteboard: json['isWhiteboard'] as bool? ?? false,
        whiteboardPage: json['whiteboardPage'] as int? ?? 0,
        whiteboardPageCount: json['whiteboardPageCount'] as int? ?? 1,
        whiteboardBackground: WhiteboardBackground.fromId(
          json['whiteboardBackground'],
        ),
        whiteboardImage: json['whiteboardImage'] == null
            ? null
            : ProjectionSlide.fromJson(
                json['whiteboardImage'] as Map<Object?, Object?>,
              ),
        whiteboardImagePlacement: WhiteboardImagePlacement.fromJson(
          json['whiteboardImagePlacement'],
        ),
        slideIndex: json['slideIndex'] as int? ?? 0,
        stepIndex: json['stepIndex'] as int? ?? 0,
        laser: laserMarkFromJson(json['laser']),
        annotations: annotationsFromJson(json['annotations']),
        invitationMode: json['invitationMode'] != null
            ? ProjectionInvitationMode.fromId(json['invitationMode'])
            : (json['showInvitation'] as bool? ?? false
                  ? ProjectionInvitationMode.corner
                  : ProjectionInvitationMode.off),
        invitationUrl: json['invitationUrl'] as String?,
        appearance: AppearanceTheme.fromId(json['appearance']),
        timer: ActivityTimer.fromJson(json['timer']),
        poll: QuickPoll.fromJson(json['poll']),
        projectedQuestion: AudienceQuestion.fromJson(json['projectedQuestion']),
        current: json['current'] == null
            ? null
            : ProjectionSlide.fromJson(
                json['current'] as Map<Object?, Object?>,
              ),
        neighbors: [
          for (final slide in json['neighbors'] as List)
            ProjectionSlide.fromJson(slide as Map<Object?, Object?>),
        ],
      );
  final String instance;
  final int revision;
  final PresentationStatus status;
  final bool isBlack, isWhiteboard;
  final int whiteboardPage;
  final int whiteboardPageCount;
  final WhiteboardBackground whiteboardBackground;
  final ProjectionSlide? whiteboardImage;
  final WhiteboardImagePlacement whiteboardImagePlacement;
  final int slideIndex, stepIndex;
  final ProjectionSlide? current;
  final List<ProjectionSlide> neighbors;
  final LaserMark? laser;
  final List<SlideAnnotation> annotations;
  final ProjectionInvitationMode invitationMode;
  bool get showInvitation => invitationMode != ProjectionInvitationMode.off;
  final String? invitationUrl;
  final AppearanceTheme appearance;
  final ActivityTimer? timer;
  final QuickPoll? poll;
  final AudienceQuestion? projectedQuestion;
  bool get showsSlide =>
      status.isActive && !isBlack && (isWhiteboard || current != null);
  bool get showsInvitation =>
      showsSlide &&
      status == PresentationStatus.presenting &&
      invitationMode != ProjectionInvitationMode.off &&
      invitationUrl != null;
  Map<String, Object?> toJson() => {
    'instance': instance,
    'revision': revision,
    'status': status.name,
    'isBlack': isBlack,
    'isWhiteboard': isWhiteboard,
    'whiteboardPage': whiteboardPage,
    'whiteboardPageCount': whiteboardPageCount,
    'whiteboardBackground': whiteboardBackground.name,
    if (whiteboardImage != null) 'whiteboardImage': whiteboardImage!.toJson(),
    'whiteboardImagePlacement': whiteboardImagePlacement.toJson(),
    'slideIndex': slideIndex,
    'stepIndex': stepIndex,
    'laser': laserMarkToJson(laser),
    if (annotations.isNotEmpty)
      'annotations': annotations.map((mark) => mark.toJson()).toList(),
    'invitationMode': invitationMode.name,
    'showInvitation': showInvitation,
    'invitationUrl': invitationUrl,
    'appearance': appearance.name,
    if (timer != null) 'timer': timer!.toJson(),
    if (poll != null) 'poll': poll!.toJson(),
    if (projectedQuestion != null)
      'projectedQuestion': projectedQuestion!.toJson(),
    'current': current?.toJson(),
    'neighbors': neighbors.map((s) => s.toJson()).toList(),
  };
}
