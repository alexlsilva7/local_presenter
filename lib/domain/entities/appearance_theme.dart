enum AppearanceTheme {
  indigoCyan('Índigo e ciano'),
  graphiteLime('Grafite e lima elétrico'),
  violetPink('Violeta e rosa digital'),
  steelOrange('Azul-aço e laranja'),
  cobaltApricot('Cobalto e damasco'),
  plumLavender('Ameixa e lavanda'),
  terracottaHoney('Terracota e mel'),
  greenLime('Verde e lima');

  const AppearanceTheme(this.label);

  final String label;
  static const standard = indigoCyan;

  static AppearanceTheme fromId(Object? id) =>
      values.where((theme) => theme.name == id).firstOrNull ?? standard;
}
