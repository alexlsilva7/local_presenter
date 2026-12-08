import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_presenter/core/exceptions/unsupported_pptx_effects.dart';
import 'package:local_presenter/data/parsers/pptx_parser.dart';
import 'package:local_presenter/domain/entities/pptx_import.dart';
import 'package:xml/xml.dart';

const ns = 'http://schemas.openxmlformats.org/presentationml/2006/main';
const relNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
XmlDocument xml(Archive zip, String name) =>
    XmlDocument.parse(utf8.decode(zip.findFile(name)!.content));
Set<String> objectIds(XmlDocument doc) => doc
    .findAllElements('cNvPr', namespaceUri: ns)
    .map((e) => e.getAttribute('id')!)
    .toSet();

Uint8List mutate(
  Uint8List original,
  String name,
  void Function(XmlDocument) edit,
) {
  final zip = ZipDecoder().decodeBytes(original);
  final document = xml(zip, name);
  edit(document);
  final data = utf8.encode(document.toXmlString());
  zip.addFile(ArchiveFile(name, data.length, data));
  return Uint8List.fromList(ZipEncoder().encode(zip));
}

void main() {
  final source = File('test/fixtures/transactions.pptx').readAsBytesSync();
  test(
    'real deck expands in presentation order, preserving all nine clicks',
    () {
      final prepared = PptxParser().prepare(source);
      expect(prepared.slides.length, 18);
      expect(prepared.frameCount, 27);
      // Slide 2 repeats its third appear click, so 27 logical steps emit 26 unique pages.
      expect(prepared.pageCount, 26);
      expect(prepared.slides.map((s) => s.frameCount), [
        1,
        4,
        3,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        1,
        3,
        3,
        1,
        1,
      ]);
      expect(prepared.slides[1].pageIndices, [1, 2, 3, 3]);
      final zip = ZipDecoder().decodeBytes(prepared.bytes);
      final ids = xml(
        zip,
        'ppt/presentation.xml',
      ).findAllElements('sldId', namespaceUri: ns).toList();
      expect(ids.length, 26);
      final rels = xml(zip, 'ppt/_rels/presentation.xml.rels');
      for (final id in ids) {
        final rid = id.getAttribute('id', namespaceUri: relNs);
        expect(
          rels.rootElement.childElements
              .where((r) => r.getAttribute('Id') == rid)
              .length,
          1,
        );
      }
      XmlDocument page(int i) => xml(zip, 'ppt/slides/lp_state_$i.xml');
      XmlDocument stepPage(int slideIdx, int stepIdx) =>
          page(prepared.slides[slideIdx].pageIndices[stepIdx] + 1);
      expect(objectIds(stepPage(1, 0)), isNot(contains('79')));
      expect(objectIds(stepPage(1, 1)), contains('79'));
      expect(objectIds(stepPage(1, 1)), isNot(contains('83')));
      expect(objectIds(stepPage(1, 2)), containsAll(['79', '83', '84']));
      expect(
        prepared.slides[1].pageIndices[3],
        prepared.slides[1].pageIndices[2],
      ); // repeated appear deduplicated
      expect(
        objectIds(stepPage(2, 0)),
        contains('106'),
      ); // initially visible exit target
      expect(objectIds(stepPage(2, 2)), isNot(contains('106')));
      expect(objectIds(stepPage(2, 2)), containsAll(['110', '111', '109']));
      expect(
        objectIds(stepPage(14, 0)),
        isNot(contains('200')),
      ); // whole group hidden
      expect(objectIds(stepPage(14, 1)), contains('200'));
      expect(objectIds(stepPage(14, 1)), isNot(contains('204')));
      expect(objectIds(stepPage(14, 2)), contains('204'));
      for (var i = 1; i <= prepared.pageCount; i++) {
        expect(page(i).findAllElements('timing', namespaceUri: ns), isEmpty);
        expect(
          page(i).findAllElements('transition', namespaceUri: ns),
          isEmpty,
        );
        expect(
          zip.findFile('ppt/slides/_rels/lp_state_$i.xml.rels'),
          isNotNull,
        );
      }
      // The parser treats document text solely as content and preserves media.
      final original = ZipDecoder().decodeBytes(source);
      expect(
        zip.findFile('ppt/media/image1.png')!.content,
        original.findFile('ppt/media/image1.png')!.content,
      );
      expect(
        zip.files.where((f) => f.isFile).every(
          (f) => f.compression == CompressionType.none,
        ),
        isTrue,
      );
    },
  );

  test('slide order follows presentation relationships, not ZIP filenames', () {
    final reversed = mutate(source, 'ppt/presentation.xml', (doc) {
      final list = doc.findAllElements('sldIdLst', namespaceUri: ns).single;
      final children = list.childElements
          .map((e) => e.copy())
          .toList()
          .reversed
          .toList();
      list.children
        ..clear()
        ..addAll(children);
    });
    final deck = PptxParser().prepare(reversed);
    expect(deck.slides.first.title, startsWith('FIM'));
    expect(deck.slides.last.title, startsWith('Transações'));
    expect(deck.frameCount, 27);
  });

  test('unsupported effects return slide-specific diagnostics, static mode is explicit', () {
    final unsupported = mutate(source, 'ppt/slides/slide2.xml', (doc) {
      doc
          .findAllElements('cTn', namespaceUri: ns)
          .firstWhere((e) => e.getAttribute('presetID') != null)
          .setAttribute('presetID', '2');
    });
    expect(
      () => PptxParser().prepare(unsupported),
      throwsA(
        isA<UnsupportedPptxEffects>().having(
          (e) => e.issues.first.slideNumber,
          'slide',
          2,
        ),
      ),
    );
    final static = PptxParser().prepare(
      unsupported,
      mode: PptxImportMode.staticSlides,
    );
    expect(static.frameCount, 18);
    final zip = ZipDecoder().decodeBytes(static.bytes);
    expect(
      objectIds(xml(zip, 'ppt/slides/lp_state_2.xml')),
      containsAll(['79', '83', '84']),
    );
  });

  test(
    'timed effects and partial paragraph targets cannot silently lose behavior',
    () {
      for (final change in ['delay', 'paragraph']) {
        final bad = mutate(source, 'ppt/slides/slide15.xml', (doc) {
          if (change == 'delay') {
            final effect = doc
                .findAllElements('cTn', namespaceUri: ns)
                .firstWhere((e) => e.getAttribute('presetID') != null);
            effect
                .findAllElements('cond', namespaceUri: ns)
                .first
                .setAttribute('delay', '300');
          } else {
            doc
                .findAllElements('spTgt', namespaceUri: ns)
                .first
                .children
                .add(
                  XmlElement(
                    XmlName.parts('txEl', prefix: 'p', namespaceUri: ns),
                  ),
                );
          }
        });
        expect(
          () => PptxParser().prepare(bad),
          throwsA(isA<UnsupportedPptxEffects>()),
        );
      }
    },
  );

  test('preserves a paragraph fade click when the slide has a transition', () {
    const drawing = 'http://schemas.openxmlformats.org/drawingml/2006/main';
    final changed = mutate(source, 'ppt/slides/slide2.xml', (doc) {
      final effect = doc
          .findAllElements('cTn', namespaceUri: ns)
          .where(
            (element) =>
                element.getAttribute('presetID') != null &&
                element.getAttribute('nodeType') == 'clickEffect',
          )
          .elementAt(1);
      effect.setAttribute('presetID', '10');
      final target = effect.findAllElements('spTgt', namespaceUri: ns).single;
      target.setAttribute('spid', '80');
      target.children.add(
        XmlDocument.parse(
          '<p:txEl xmlns:p="$ns"><p:pRg st="1" end="1"/></p:txEl>',
        ).rootElement.copy(),
      );
      final fade = XmlDocument.parse(
        '<p:animEffect xmlns:p="$ns" filter="fade" transition="in">'
        '<p:cBhvr><p:cTn dur="300"/><p:tgtEl>'
        '<alternate:spTgt xmlns:alternate="$ns" spid="80">'
        '<alternate:txEl><alternate:pRg end="1" st="1"/></alternate:txEl>'
        '</alternate:spTgt></p:tgtEl></p:cBhvr></p:animEffect>',
      );
      effect
          .getElement('childTnLst', namespaceUri: ns)!
          .children
          .add(fade.rootElement.copy());
      final timing = doc.rootElement.getElement('timing', namespaceUri: ns)!;
      doc.rootElement.children.insert(
        doc.rootElement.children.indexOf(timing),
        XmlElement(XmlName.parts('transition', prefix: 'p', namespaceUri: ns)),
      );
    });
    final prepared = PptxParser().prepare(changed);
    expect(prepared.transitionCount, 1);
    expect(prepared.frameCount, 27);
    final zip = ZipDecoder().decodeBytes(prepared.bytes);
    XmlElement animatedParagraph(XmlDocument document) {
      final properties = document
          .findAllElements('cNvPr', namespaceUri: ns)
          .firstWhere((element) => element.getAttribute('id') == '80');
      final shape = properties.parent!.parent! as XmlElement;
      return shape.findAllElements('p', namespaceUri: drawing).elementAt(1);
    }

    final before = xml(zip, 'ppt/slides/lp_state_3.xml');
    expect(before.findAllElements('transition', namespaceUri: ns), isEmpty);
    expect(
      animatedParagraph(before)
          .findAllElements('noFill', namespaceUri: drawing),
      isNotEmpty,
    );
    final after = xml(zip, 'ppt/slides/lp_state_4.xml');
    expect(
      animatedParagraph(after).findAllElements('noFill', namespaceUri: drawing),
      isEmpty,
    );
  });

  test(
    'fade exit without a separate visibility event hides the click target',
    () {
      final changed = mutate(source, 'ppt/slides/slide3.xml', (doc) {
        final effect = doc
            .findAllElements('cTn', namespaceUri: ns)
            .firstWhere(
              (element) =>
                  element.getAttribute('presetID') != null &&
                  element.getAttribute('presetClass') == 'exit',
            );
        final target = effect.findAllElements('spTgt', namespaceUri: ns).single;
        final id = target.getAttribute('spid');
        final behaviors = effect.getElement('childTnLst', namespaceUri: ns)!;
        behaviors.children
          ..clear()
          ..add(
            XmlDocument.parse(
              '<p:animEffect xmlns:p="$ns" filter="fade" transition="out">'
              '<p:cBhvr><p:cTn dur="500"/><p:tgtEl><p:spTgt spid="$id"/>'
              '</p:tgtEl></p:cBhvr></p:animEffect>',
            ).rootElement.copy(),
          );
        effect.setAttribute('presetID', '10');
      });

      final prepared = PptxParser().prepare(changed);
      expect(prepared.frameCount, 27);
      expect(prepared.pageCount, 26);
      final zip = ZipDecoder().decodeBytes(prepared.bytes);
      final firstStepPage = prepared.slides[2].pageIndices[0] + 1;
      final lastStepPage = prepared.slides[2].pageIndices[2] + 1;
      expect(
        objectIds(xml(zip, 'ppt/slides/lp_state_$firstStepPage.xml')),
        contains('106'),
      );
      expect(
        objectIds(xml(zip, 'ppt/slides/lp_state_$lastStepPage.xml')),
        isNot(contains('106')),
      );
    },
  );

  test('invalid ZIP and incomplete packages fail', () {
    expect(
      () => PptxParser().prepare(Uint8List.fromList([1, 2, 3])),
      throwsA(anything),
    );
    expect(
      () => PptxParser().prepare(
        Uint8List.fromList(ZipEncoder().encode(Archive())),
      ),
      throwsA(anything),
    );
  });
}
