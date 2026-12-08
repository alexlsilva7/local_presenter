enum AudienceNavigation { live, review, free }

typedef SlidePosition = ({int slideIndex, int stepIndex});

int compareSlidePositions(SlidePosition a, SlidePosition b) {
  final slideOrder = a.slideIndex.compareTo(b.slideIndex);
  return slideOrder == 0 ? a.stepIndex.compareTo(b.stepIndex) : slideOrder;
}
