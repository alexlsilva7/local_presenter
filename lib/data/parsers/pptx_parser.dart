import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import '../../core/exceptions/app_exception.dart';
import '../../core/exceptions/unsupported_pptx_effects.dart';
import '../../domain/entities/pptx_import.dart';

const _presentationNs =
    'http://schemas.openxmlformats.org/presentationml/2006/main';
const _drawingNs = 'http://schemas.openxmlformats.org/drawingml/2006/main';
const _officeRelNs =
    'http://schemas.openxmlformats.org/officeDocument/2006/relationships';
const _packageRelNs =
    'http://schemas.openxmlformats.org/package/2006/relationships';
const _contentNs =
    'http://schemas.openxmlformats.org/package/2006/content-types';

Iterable<XmlElement> _paragraphs(XmlElement shape) =>
    shape
        .getElement('txBody', namespaceUri: _presentationNs)
        ?.childElements
        .where(
          (element) =>
              element.name.local == 'p' && element.namespaceUri == _drawingNs,
        ) ??
    const [];

({String id, ({int first, int last})? paragraphs})? _animationTarget(
  XmlElement element,
) {
  final id = element.getAttribute('spid');
  if (id == null) return null;
  if (element.childElements.isEmpty) return (id: id, paragraphs: null);
  final text = element.getElement('txEl', namespaceUri: _presentationNs);
  if (text == null ||
      element.childElements.length != 1 ||
      text.childElements.length != 1) {
    return null;
  }
  final range = text.getElement('pRg', namespaceUri: _presentationNs);
  final first = int.tryParse(range?.getAttribute('st') ?? '');
  final last = int.tryParse(range?.getAttribute('end') ?? '');
  if (first == null || last == null || first < 0 || last < first) return null;
  return (id: id, paragraphs: (first: first, last: last));
}

void _hideParagraph(XmlElement paragraph) {
  final prefix = paragraph.name.prefix;
  XmlElement drawing(String name, [List<XmlNode> children = const []]) =>
      XmlElement(
        XmlName.parts(name, prefix: prefix, namespaceUri: _drawingNs),
        const [],
        children,
      );
  final properties =
      paragraph.getElement('pPr', namespaceUri: _drawingNs) ?? drawing('pPr');
  if (properties.parent == null) paragraph.children.insert(0, properties);
  properties.children.removeWhere(
    (node) => node is XmlElement && node.name.local.startsWith('buClr'),
  );
  final bulletColor = XmlElement(
    XmlName.parts('srgbClr', prefix: prefix, namespaceUri: _drawingNs),
    [XmlAttribute(XmlName.parts('val'), '000000')],
    [
      XmlElement(
        XmlName.parts('alpha', prefix: prefix, namespaceUri: _drawingNs),
        [XmlAttribute(XmlName.parts('val'), '0')],
      ),
    ],
  );
  final bulletIndex = properties.children.indexWhere(
    (node) =>
        node is XmlElement &&
        [
          'buSzTx',
          'buSzPct',
          'buSzPts',
          'buFontTx',
          'buFont',
          'buNone',
          'buAutoNum',
          'buChar',
          'buBlip',
          'tabLst',
          'defRPr',
          'extLst',
        ].contains(node.name.local),
  );
  properties.children.insert(
    bulletIndex < 0 ? properties.children.length : bulletIndex,
    drawing('buClr', [bulletColor]),
  );
  for (final run in paragraph.childElements.where(
    (element) => ['r', 'fld', 'br'].contains(element.name.local),
  )) {
    final style =
        run.getElement('rPr', namespaceUri: _drawingNs) ?? drawing('rPr');
    if (style.parent == null) run.children.insert(0, style);
    style.children.removeWhere(
      (node) =>
          node is XmlElement &&
          [
            'noFill',
            'solidFill',
            'gradFill',
            'blipFill',
            'pattFill',
            'grpFill',
          ].contains(node.name.local),
    );
    final line = style.getElement('ln', namespaceUri: _drawingNs);
    style.children.insert(
      line == null ? 0 : style.children.indexOf(line) + 1,
      drawing('noFill'),
    );
  }
}

class PreparedPptxSlide {
  const PreparedPptxSlide(
    this.title,
    this.frameCount,
    this.notes, {
    required this.pageIndices,
  });
  final String title;
  final int frameCount;
  final String notes;
  final List<int> pageIndices;
}

class PreparedPptx {
  const PreparedPptx(
    this.bytes,
    this.slides, {
    required this.pageCount,
    this.transitionCount = 0,
  });
  final Uint8List bytes;
  final List<PreparedPptxSlide> slides;
  final int pageCount;
  final int transitionCount;
  int get frameCount => slides.fold(0, (sum, slide) => sum + slide.frameCount);
}

/// Expands the supported click timeline into ordinary, absolute-positioned
/// slides. It never extracts arbitrary ZIP paths to disk or executes slide code.
class PptxParser {
  PreparedPptx prepare(
    Uint8List bytes, {
    PptxImportMode mode = PptxImportMode.preserveSteps,
  }) {
    final archive = ZipDecoder().decodeBytes(bytes, verify: true);
    final parts = <String, List<int>>{};
    var size = 0;
    for (final file in archive.files.where((f) => f.isFile)) {
      final name = p.posix.normalize(file.name);
      if (name.startsWith('../') ||
          p.posix.isAbsolute(name) ||
          parts.containsKey(name)) {
        throw const AppException('O PPTX contém caminhos inválidos.');
      }
      size += file.size;
      if (size > 512 * 1024 * 1024) {
        throw const AppException(
          'O PPTX excede o limite de 512 MB descompactado.',
        );
      }
      parts[name] = file.content;
    }
    XmlDocument read(String name) {
      final data = parts[name];
      if (data == null) throw const AppException('Estrutura PPTX incompleta.');
      return XmlDocument.parse(utf8.decode(data));
    }

    void write(String name, XmlDocument xml) =>
        parts[name] = utf8.encode(xml.toXmlString());
    final presentation = read('ppt/presentation.xml');
    final rels = read('ppt/_rels/presentation.xml.rels');
    final types = read('[Content_Types].xml');
    final ids = presentation.rootElement.getElement(
      'sldIdLst',
      namespaceUri: _presentationNs,
    );
    if (ids == null || ids.childElements.isEmpty) {
      throw const AppException('O PPTX não contém slides.');
    }
    final slideIds = ids.childElements.toList();
    final relationships = {
      for (final rel in rels.rootElement.childElements)
        rel.getAttribute('Id'): rel,
    };
    final prepared = <PreparedPptxSlide>[];
    final issues = <PptxCompatibilityIssue>[];
    var transitionCount = 0;
    final expanded =
        <
          ({
            String title,
            String notes,
            XmlDocument slide,
            String source,
            List<Map<String, bool>> states,
          })
        >[];
    for (var i = 0; i < slideIds.length; i++) {
      final rel =
          relationships[slideIds[i].getAttribute(
            'id',
            namespaceUri: _officeRelNs,
          )];
      if (rel == null || rel.getAttribute('TargetMode') == 'External') {
        throw const AppException('Relacionamento de slide inválido.');
      }
      final source = p.posix.normalize(
        p.posix.join('ppt', rel.getAttribute('Target')!),
      );
      final slide = read(source);
      if (slide.rootElement.getElement(
            'transition',
            namespaceUri: _presentationNs,
          ) !=
          null) {
        transitionCount++;
      }
      final states = mode == PptxImportMode.staticSlides
          ? [<String, bool>{}]
          : _states(slide, i + 1, issues);
      final title = slide.rootElement.descendants
          .whereType<XmlElement>()
          .where((e) => e.name.local == 't' && e.namespaceUri == _drawingNs)
          .map((e) => e.innerText)
          .take(6)
          .join(' ')
          .trim();
      var notes = '';
      final relPath =
          '${p.posix.dirname(source)}/_rels/${p.posix.basename(source)}.rels';
      if (parts.containsKey(relPath)) {
        final noteRels = read(relPath);
        for (final relationship in noteRels.rootElement.childElements) {
          if (!(relationship.getAttribute('Type') ?? '').endsWith(
                '/notesSlide',
              ) ||
              relationship.getAttribute('TargetMode') == 'External') {
            continue;
          }
          final target = relationship.getAttribute('Target');
          if (target == null) continue;
          final notePath = p.posix.normalize(
            p.posix.join(p.posix.dirname(source), target),
          );
          if (!parts.containsKey(notePath)) continue;
          final doc = read(notePath);
          final shapes = doc.descendants.whereType<XmlElement>().where(
            (e) =>
                e.name.local == 'sp' &&
                e.namespaceUri == _presentationNs &&
                e.descendants.whereType<XmlElement>().any(
                  (n) =>
                      n.name.local == 'ph' && n.getAttribute('type') == 'body',
                ),
          );
          notes = shapes
              .expand(
                (shape) => shape.descendants
                    .whereType<XmlElement>()
                    .where(
                      (e) =>
                          e.name.local == 'p' && e.namespaceUri == _drawingNs,
                    )
                    .map(
                      (paragraph) => paragraph.descendants
                          .whereType<XmlElement>()
                          .where(
                            (e) =>
                                e.name.local == 't' &&
                                e.namespaceUri == _drawingNs,
                          )
                          .map((e) => e.innerText)
                          .join(),
                    ),
              )
              .join('\n')
              .trim();
          break;
        }
      }
      expanded.add((
        title: title.isEmpty ? 'Slide ${i + 1}' : title,
        notes: notes,
        slide: slide,
        source: source,
        states: states,
      ));
    }
    if (issues.isNotEmpty) {
      throw UnsupportedPptxEffects(List.unmodifiable(issues));
    }
    ids.children.clear();
    rels.rootElement.children.removeWhere(
      (e) =>
          e is XmlElement && (e.getAttribute('Type') ?? '').endsWith('/slide'),
    );
    var page = 0;
    for (final item in expanded) {
      // Deduplicate states on the same slide whose effective hidden-target set
      // is identical (e.g. repeated appear clicks) while keeping all logical steps.
      final uniqueStates = <Map<String, bool>>[];
      final seen = <String, int>{};
      final pageIndices = <int>[];
      for (final state in item.states) {
        final hidden =
            state.entries.where((e) => !e.value).map((e) => e.key).toList()
              ..sort();
        final signature = hidden.join('\x00');
        final existing = seen[signature];
        if (existing != null) {
          pageIndices.add(existing);
        } else {
          final assignedPage = page + uniqueStates.length;
          seen[signature] = assignedPage;
          uniqueStates.add(state);
          pageIndices.add(assignedPage);
        }
      }
      prepared.add(
        PreparedPptxSlide(
          item.title,
          item.states.length,
          item.notes,
          pageIndices: List.unmodifiable(pageIndices),
        ),
      );
      for (var stateIndex = 0; stateIndex < uniqueStates.length; stateIndex++) {
        final state = uniqueStates[stateIndex];
        final slide = stateIndex == uniqueStates.length - 1
            ? item.slide
            : item.slide.copy();
        final root = slide.rootElement;
        root.removeAttribute('show'); // Every logical slide remains selectable.
        root.children.removeWhere(
          (e) =>
              e is XmlElement &&
              e.namespaceUri == _presentationNs &&
              ['timing', 'transition'].contains(e.name.local),
        );
        final tree = root
            .getElement('cSld', namespaceUri: _presentationNs)
            ?.getElement('spTree', namespaceUri: _presentationNs);
        if (tree == null) {
          throw const AppException('Slide sem conteúdo válido.');
        }
        // Remove a whole target, including a group, without changing transforms
        // or z-order of any retained object.
        if (state.isNotEmpty) {
          for (final element
              in tree.descendants.whereType<XmlElement>().toList().reversed) {
            if (![
                  'sp',
                  'pic',
                  'grpSp',
                  'cxnSp',
                  'graphicFrame',
                ].contains(element.name.local) ||
                element.namespaceUri != _presentationNs) {
              continue;
            }
            final properties = element.childElements
                .where((e) => e.name.local.startsWith('nv'))
                .expand((e) => e.childElements)
                .where((e) => e.name.local == 'cNvPr');
            final id = properties.firstOrNull?.getAttribute('id');
            if (id == null) continue;
            if (state[id] == false) {
              element.parent?.children.remove(element);
            } else if (element.name.local == 'sp') {
              for (final (index, paragraph) in _paragraphs(element).indexed) {
                if (state['$id:$index'] == false) {
                  _hideParagraph(paragraph);
                }
              }
            }
          }
        }
        // Keep clones beside their original so relative media/layout targets
        // remain valid. New names cannot collide with source slide parts.
        final name = '${p.posix.dirname(item.source)}/lp_state_${page + 1}.xml';
        if (parts.containsKey(name)) {
          throw const AppException('Nome reservado no PPTX.');
        }
        write(name, slide);
        final oldRels =
            '${p.posix.dirname(item.source)}/_rels/${p.posix.basename(item.source)}.rels';
        if (parts.containsKey(oldRels)) {
          parts['${p.posix.dirname(name)}/_rels/${p.posix.basename(name)}.rels'] =
              parts[oldRels]!;
        }
        var rid = 'lpState${page + 1}';
        while (relationships.containsKey(rid)) {
          rid = '${rid}_';
        }
        final id = XmlElement(
          XmlName.parts(
            'sldId',
            prefix: ids.name.prefix,
            namespaceUri: _presentationNs,
          ),
          [
            XmlAttribute(XmlName.parts('id'), '${100000 + page}'),
            XmlAttribute(
              XmlName.parts('id', prefix: 'r', namespaceUri: _officeRelNs),
              rid,
            ),
          ],
        );
        ids.children.add(id);
        rels.rootElement.children.add(
          XmlElement(XmlName.parts('Relationship'), [
            XmlAttribute(XmlName.parts('Id'), rid),
            XmlAttribute(XmlName.parts('Type'), '$_officeRelNs/slide'),
            XmlAttribute(
              XmlName.parts('Target'),
              p.posix.relative(name, from: 'ppt'),
            ),
          ]),
        );
        types.rootElement.children.add(
          XmlElement(XmlName.parts('Override'), [
            XmlAttribute(XmlName.parts('PartName'), '/$name'),
            XmlAttribute(
              XmlName.parts('ContentType'),
              'application/vnd.openxmlformats-officedocument.presentationml.slide+xml',
            ),
          ]),
        );
        page++;
      }
    }
    // New nodes inherit the default namespaces of package relationships/types.
    assert(rels.rootElement.namespaceUri == _packageRelNs);
    assert(types.rootElement.namespaceUri == _contentNs);
    write('ppt/presentation.xml', presentation);
    write('ppt/_rels/presentation.xml.rels', rels);
    write('[Content_Types].xml', types);
    // The expanded PPTX is ephemeral input for LibreOffice; storing entries
    // uncompressed avoids re-deflating large media assets in pure Dart.
    final output = Archive();
    for (final entry in parts.entries) {
      output.addFile(
        ArchiveFile.noCompress(entry.key, entry.value.length, entry.value),
      );
    }
    return PreparedPptx(
      Uint8List.fromList(
        ZipEncoder().encode(output, level: DeflateLevel.none),
      ),
      List.unmodifiable(prepared),
      pageCount: page,
      transitionCount: transitionCount,
    );
  }

  List<Map<String, bool>> _states(
    XmlDocument slide,
    int number,
    List<PptxCompatibilityIssue> issues,
  ) {
    void unsupported(String description) =>
        issues.add(PptxCompatibilityIssue(number, description));
    final root = slide.rootElement;
    final nodes = root.descendants.whereType<XmlElement>().toList();
    if (nodes.any(
      (e) => ['videoFile', 'audioFile', 'media'].contains(e.name.local),
    )) {
      unsupported('áudio ou vídeo');
    }
    final timing = root.getElement('timing', namespaceUri: _presentationNs);
    if (timing == null) return [<String, bool>{}];
    final timelines = timing.descendants
        .whereType<XmlElement>()
        .where(
          (e) =>
              e.name.local == 'cTn' && e.getAttribute('nodeType') == 'mainSeq',
        )
        .toList();
    if (timelines.length != 1) {
      unsupported('sequência de animação não reconhecida');
      return [<String, bool>{}];
    }
    final groups =
        timelines.single
            .getElement('childTnLst', namespaceUri: _presentationNs)
            ?.childElements
            .toList() ??
        [];
    final steps = <List<({String id, bool visible})>>[];
    final initial = <String, bool>{};
    final supportedBehaviors = <XmlElement>{};
    for (final group in groups) {
      final fadeConditions = <XmlElement>{};
      final timedConditions = group.descendants.whereType<XmlElement>().where(
        (e) =>
            e.name.local == 'cond' &&
            (![null, '0', 'indefinite'].contains(e.getAttribute('delay')) ||
                e.getAttribute('evt') != null),
      );
      final repeated = group.descendants.whereType<XmlElement>().any(
        (e) =>
            e.name.local == 'cTn' &&
            [
              'repeatCount',
              'repeatDur',
              'autoRev',
              'accel',
              'decel',
              'spd',
            ].any((a) => e.getAttribute(a) != null),
      );
      final effects = group.descendants
          .whereType<XmlElement>()
          .where(
            (e) => e.name.local == 'cTn' && e.getAttribute('presetID') != null,
          )
          .toList();
      final updates = <({String id, bool visible})>[];
      if (effects.isEmpty) unsupported('etapa sem efeito reconhecido');
      for (var i = 0; i < effects.length; i++) {
        final effect = effects[i];
        final type = effect.getAttribute('presetClass');
        final trigger = effect.getAttribute('nodeType');
        final preset = effect.getAttribute('presetID');
        final fades = effect
            .findAllElements('animEffect', namespaceUri: _presentationNs)
            .toList();
        final fade =
            fades.length == 1 &&
            fades.single.getAttribute('filter') == 'fade' &&
            fades.single.getAttribute('transition') ==
                (type == 'entr' ? 'in' : 'out');
        if ((preset != '1' && !fade) ||
            ![null, '0'].contains(effect.getAttribute('presetSubtype')) ||
            !['entr', 'exit'].contains(type) ||
            (i == 0 ? trigger != 'clickEffect' : trigger != 'withEffect')) {
          unsupported(
            'efeito ${type ?? "desconhecido"}/${effect.getAttribute('presetID') ?? "?"} ou disparo automático',
          );
          continue;
        }
        final sets = effect.descendants
            .whereType<XmlElement>()
            .where((e) => e.name.local == 'set')
            .toList();
        if (sets.length > 1 || (sets.isEmpty && !fade)) {
          unsupported('animação de objeto ou parágrafo');
          continue;
        }
        final set = sets.singleOrNull;
        final behavior = (set ?? fades.single).getElement(
          'cBhvr',
          namespaceUri: _presentationNs,
        );
        final targets =
            behavior
                ?.findAllElements('spTgt', namespaceUri: _presentationNs)
                .toList() ??
            [];
        final attrs =
            behavior
                ?.findAllElements('attrName', namespaceUri: _presentationNs)
                .map((e) => e.innerText)
                .toList() ??
            [];
        final value = set
            ?.getElement('to', namespaceUri: _presentationNs)
            ?.getElement('strVal', namespaceUri: _presentationNs)
            ?.getAttribute('val');
        final duration = behavior
            ?.getElement('cTn', namespaceUri: _presentationNs)
            ?.getAttribute('dur');
        final fadeDuration = fade
            ? int.tryParse(
                fades.single
                        .getElement('cBhvr', namespaceUri: _presentationNs)
                        ?.getElement('cTn', namespaceUri: _presentationNs)
                        ?.getAttribute('dur') ??
                    '',
              )
            : null;
        final internalTiming = <XmlElement>{};
        if (fade && type == 'exit' && fadeDuration != null && set != null) {
          for (final condition in set.findAllElements(
            'cond',
            namespaceUri: _presentationNs,
          )) {
            final delay = int.tryParse(condition.getAttribute('delay') ?? '');
            if (condition.getAttribute('evt') == null &&
                delay != null &&
                delay >= 0 &&
                delay <= fadeDuration) {
              internalTiming.add(condition);
            }
          }
        }
        final delayed = effect
            .findAllElements('cond', namespaceUri: _presentationNs)
            .any(
              (condition) =>
                  ![null, '0'].contains(condition.getAttribute('delay')) &&
                  !internalTiming.contains(condition),
            );
        if (targets.length != 1 ||
            (set != null &&
                (attrs.length != 1 ||
                    attrs.single != 'style.visibility' ||
                    !['visible', 'hidden'].contains(value) ||
                    duration != '1')) ||
            delayed) {
          unsupported('visibilidade com temporização ou alvo não suportado');
          continue;
        }
        final target = _animationTarget(targets.single);
        final properties = target == null
            ? null
            : nodes
                  .where(
                    (element) =>
                        element.name.local == 'cNvPr' &&
                        element.getAttribute('id') == target.id,
                  )
                  .firstOrNull;
        if (target == null || properties == null) {
          unsupported('alvo de animação inválido');
          continue;
        }
        final visible = set == null ? type == 'entr' : value == 'visible';
        if (fade) {
          final fadeTargets = fades.single.findAllElements(
            'spTgt',
            namespaceUri: _presentationNs,
          );
          if (fadeTargets.length != 1 ||
              _animationTarget(fadeTargets.single) != target) {
            unsupported(
              'alvo do esmaecimento diferente do alvo de visibilidade',
            );
            continue;
          }
        }
        final paragraphs = target.paragraphs;
        if (paragraphs == null) {
          initial.putIfAbsent(target.id, () => !visible);
          updates.add((id: target.id, visible: visible));
        } else {
          final shape = properties.parent?.parent;
          final paragraphCount = shape is XmlElement
              ? _paragraphs(shape).length
              : 0;
          if (paragraphs.last >= paragraphCount) {
            unsupported('intervalo de parágrafos não suportado');
            continue;
          }
          for (
            var index = paragraphs.first;
            index <= paragraphs.last;
            index++
          ) {
            final key = '${target.id}:$index';
            initial.putIfAbsent(key, () => !visible);
            updates.add((id: key, visible: visible));
          }
        }
        if (set != null) supportedBehaviors.add(set);
        if (fade) supportedBehaviors.add(fades.single);
        fadeConditions.addAll(internalTiming);
      }
      if (timedConditions.any(
            (condition) => !fadeConditions.contains(condition),
          ) ||
          repeated) {
        unsupported('disparo temporizado, repetição ou interação com objeto');
      }
      steps.add(updates);
    }
    // Fail closed rather than silently discarding other animation behavior.
    if (timing.descendants.whereType<XmlElement>().any(
      (e) =>
          ((e.name.local.startsWith('anim') &&
                  !supportedBehaviors.contains(e)) ||
              [
                'audio',
                'video',
                'cmd',
                'excl',
                'iterate',
              ].contains(e.name.local)) ||
          (e.name.local == 'set' && !supportedBehaviors.contains(e)) ||
          (e.name.local == 'cTn' &&
              e.getAttribute('nodeType') == 'interactiveSeq'),
    )) {
      unsupported('comportamento de animação adicional');
    }
    final states = <Map<String, bool>>[Map.of(initial)];
    for (final step in steps) {
      final state = Map<String, bool>.of(states.last);
      for (final update in step) {
        state[update.id] = update.visible;
      }
      states.add(state);
    }
    return states;
  }
}
