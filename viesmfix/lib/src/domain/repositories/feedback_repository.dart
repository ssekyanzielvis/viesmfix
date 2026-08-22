import 'package:dartz/dartz.dart';
import '../../core/errors/failures.dart';

abstract class FeedbackRepository {
  /// Submit user feedback to the database
  Future<Either<Failure, void>> submitFeedback({
    required String category,
    required String subject,
    required String message,
  });
}
