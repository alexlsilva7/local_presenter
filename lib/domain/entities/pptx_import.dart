enum PptxImportMode { preserveSteps, staticSlides }

class PptxCompatibilityIssue {
  const PptxCompatibilityIssue(this.slideNumber, this.description);
  final int slideNumber;
  final String description;
  @override
  String toString() => 'Slide $slideNumber: $description';
}
