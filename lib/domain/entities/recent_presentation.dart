class RecentPresentation {
  RecentPresentation({required this.title, required Iterable<String> paths})
    : paths = List.unmodifiable(paths);

  final String title;
  final List<String> paths;
}
