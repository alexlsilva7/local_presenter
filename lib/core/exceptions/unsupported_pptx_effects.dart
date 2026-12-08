import '../../domain/entities/pptx_import.dart';
import 'app_exception.dart';

class UnsupportedPptxEffects extends AppException {
  UnsupportedPptxEffects(this.issues)
    : super('Esta apresentação contém efeitos ainda não suportados.');
  final List<PptxCompatibilityIssue> issues;
}
