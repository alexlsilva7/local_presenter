import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/ui/app_theme.dart';
import '../../domain/entities/projection.dart';
import '../widgets/laser_overlay.dart';
import '../widgets/whiteboard.dart';
import '../widgets/slide_annotation_overlay.dart';
import 'projection_view_model.dart';
import 'widgets/projection_invitation.dart';
import 'widgets/projection_poll_overlay.dart';
import 'widgets/projection_question_overlay.dart';
import 'widgets/projection_timer_overlay.dart';

class ProjectionView extends StatefulWidget {
  const ProjectionView({super.key, required this.viewModel});
  final ProjectionViewModel viewModel;
  @override
  State<ProjectionView> createState() => _ProjectionViewState();
}

class _ProjectionViewState extends State<ProjectionView> {
  ProjectionViewModel get vm => widget.viewModel;
  @override
  void initState() {
    super.initState();
    vm.addListener(_changed);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (mounted) await vm.initialize();
    });
  }

  void _changed() {
    if (!mounted) return;
    final snapshot = vm.snapshot;
    if (snapshot != null) {
      for (final slide in snapshot.neighbors) {
        precacheImage(FileImage(File(slide.path)), context, onError: (_, _) {});
      }
      if (!snapshot.showsSlide || snapshot.isWhiteboard) {
        _frameReady(snapshot.revision);
      }
    }
    setState(() {});
  }

  void _frameReady(int revision, {bool failed = false}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) vm.frameReady(revision, failed: failed);
    });
  }

  @override
  void dispose() {
    vm.removeListener(_changed);
    vm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = vm.snapshot;
    return CallbackShortcuts(
      bindings: {
        for (final key in [
          LogicalKeyboardKey.arrowRight,
          LogicalKeyboardKey.pageDown,
          LogicalKeyboardKey.space,
        ])
          SingleActivator(key): () => vm.command('next'),
        for (final key in [
          LogicalKeyboardKey.arrowLeft,
          LogicalKeyboardKey.pageUp,
        ])
          SingleActivator(key): () => vm.command('previous'),
        const SingleActivator(
          LogicalKeyboardKey.keyB,
          includeRepeats: false,
        ): () =>
            vm.command('black'),
        const SingleActivator(
          LogicalKeyboardKey.keyQ,
          shift: true,
          includeRepeats: false,
        ): () =>
            vm.command('invitation'),
        const SingleActivator(
          LogicalKeyboardKey.keyW,
          includeRepeats: false,
        ): () =>
            vm.command('whiteboard'),
        const SingleActivator(LogicalKeyboardKey.escape): () =>
            vm.command('close'),
      },
      child: Focus(
        autofocus: true,
        child: MouseRegion(
          cursor: SystemMouseCursors.none,
          child: Scaffold(
            backgroundColor: Colors.black,
            body: Stack(
              fit: StackFit.expand,
              children: [
                if (snapshot?.showsSlide == true && snapshot!.isWhiteboard)
                  Center(
                    child: Whiteboard(
                      background: snapshot.whiteboardBackground,
                      backgroundImage: snapshot.whiteboardImage == null
                          ? null
                          : Image.file(
                              File(snapshot.whiteboardImage!.path),
                              fit: BoxFit.contain,
                              errorBuilder: (_, _, _) =>
                                  const SizedBox.shrink(),
                            ),
                      backgroundImagePlacement:
                          snapshot.whiteboardImagePlacement,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          ValueListenableBuilder(
                            valueListenable: vm.annotations,
                            builder: (context, marks, _) =>
                                SlideAnnotationOverlay(
                                  slideSize: whiteboardSize,
                                  marks: marks,
                                ),
                          ),
                          LaserOverlay(
                            position: vm.laser,
                            slideSize: whiteboardSize,
                          ),
                        ],
                      ),
                    ),
                  )
                else if (snapshot?.showsSlide == true)
                  Image.file(
                    File(snapshot!.current!.path),
                    key: ValueKey(snapshot.current!.path),
                    fit: BoxFit.contain,
                    semanticLabel: snapshot.current!.title,
                    frameBuilder: (context, child, frame, sync) {
                      if (frame == null && !sync) return child;
                      _frameReady(snapshot.revision);
                      return Stack(
                        fit: StackFit.expand,
                        children: [
                          child,
                          ValueListenableBuilder(
                            valueListenable: vm.annotations,
                            builder: (context, marks, _) =>
                                SlideAnnotationOverlay(
                                  slideSize: Size(
                                    snapshot.current!.width.toDouble(),
                                    snapshot.current!.height.toDouble(),
                                  ),
                                  marks: marks,
                                ),
                          ),
                          LaserOverlay(
                            position: vm.laser,
                            slideSize: Size(
                              snapshot.current!.width.toDouble(),
                              snapshot.current!.height.toDouble(),
                            ),
                          ),
                        ],
                      );
                    },
                    errorBuilder: (context, error, stack) {
                      _frameReady(snapshot.revision, failed: true);
                      return const SizedBox.expand();
                    },
                  ),
                if (snapshot?.status.isActive == true &&
                    !snapshot!.isBlack &&
                    snapshot.poll?.showResultsOnProjection == true)
                  Theme(
                    data: appTheme(
                      dark: true,
                      appearance: snapshot.appearance,
                    ),
                    child: ProjectionPollOverlay(
                      poll: snapshot.poll!,
                      appearance: snapshot.appearance,
                    ),
                  ),
                if (snapshot?.status.isActive == true &&
                    !snapshot!.isBlack &&
                    snapshot.projectedQuestion != null)
                  Theme(
                    data: appTheme(
                      dark: true,
                      appearance: snapshot.appearance,
                    ),
                    child: ProjectionQuestionOverlay(
                      question: snapshot.projectedQuestion!,
                      appearance: snapshot.appearance,
                    ),
                  ),
                if (snapshot?.showsInvitation == true)
                  Theme(
                    data: appTheme(appearance: snapshot!.appearance),
                    child: ProjectionInvitation(
                      url: snapshot.invitationUrl!,
                      fullscreen:
                          snapshot.invitationMode ==
                          ProjectionInvitationMode.fullscreen,
                    ),
                  ),
                if (snapshot?.status.isActive == true &&
                    snapshot!.timer != null)
                  Theme(
                    data: appTheme(
                      dark: true,
                      appearance: snapshot.appearance,
                    ),
                    child: ProjectionTimerOverlay(
                      timer: snapshot.timer!,
                      appearance: snapshot.appearance,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
