import 'package:dartz/dartz.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:dio/dio.dart';
import '../../core/errors/failures.dart';
import '../../domain/repositories/feedback_repository.dart';
import '../../services/api/backend_api_service.dart';

class FeedbackRepositoryImpl implements FeedbackRepository {
  final SupabaseClient supabase;

  FeedbackRepositoryImpl({required this.supabase});

  @override
  Future<Either<Failure, void>> submitFeedback({
    required String category,
    required String subject,
    required String message,
  }) async {
    try {
      await BackendApiService.instance.submitSupportTicket(
        category: category,
        subject: subject,
        message: message,
      );

      return const Right(null);
    } on DioException catch (e) {
      return Left(ServerFailure(e.message ?? 'Unknown API error'));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
