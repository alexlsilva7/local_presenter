import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/data/repositories/settings/audience_navigation_preferences.dart';
import 'package:local_presenter/domain/entities/audience_navigation.dart';

void main() {
  test('navigation preference survives a new preferences instance', () async {
    final directory = await Directory.systemTemp.createTemp(
      'audience_navigation_test',
    );
    addTearDown(() => directory.delete(recursive: true));
    final preferences = AudienceNavigationPreferences(
      directoryProvider: () async => directory,
    );
    expect(await preferences.load(), AudienceNavigation.live);
    await preferences.save(AudienceNavigation.review);
    await preferences.save(AudienceNavigation.free);
    final reopened = AudienceNavigationPreferences(
      directoryProvider: () async => directory,
    );
    expect(await reopened.load(), AudienceNavigation.free);
  });
}
