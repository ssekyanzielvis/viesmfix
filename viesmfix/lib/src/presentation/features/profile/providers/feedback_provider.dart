import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../data/repositories/feedback_repository_impl.dart';
import '../../../../domain/repositories/feedback_repository.dart';

final feedbackRepositoryProvider = Provider<FeedbackRepository>((ref) {
  return FeedbackRepositoryImpl(supabase: Supabase.instance.client);
});

final feedbackSubmitProvider = StateNotifierProvider<FeedbackSubmitNotifier, AsyncValue<void>>((ref) {
  return FeedbackSubmitNotifier(ref.watch(feedbackRepositoryProvider));
});

class FeedbackSubmitNotifier extends StateNotifier<AsyncValue<void>> {
  final FeedbackRepository repository;

  FeedbackSubmitNotifier(this.repository) : super(const AsyncData(null));

  Future<bool> submit({
    required String category,
    required String subject,
    required String message,
  }) async {
    state = const AsyncLoading();
    final result = await repository.submitFeedback(
      category: category,
      subject: subject,
      message: message,
    );
    
    return result.fold(
      (failure) {
        state = AsyncError(failure.message, StackTrace.current);
        return false;
      },
      (_) {
        state = const AsyncData(null);
        return true;
      },
    );
  }
}
