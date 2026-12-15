import 'package:flutter/material.dart';

class LegalDocumentScreen extends StatelessWidget {
  final String title;
  final List<({String heading, String body})> sections;

  const LegalDocumentScreen({
    super.key,
    required this.title,
    required this.sections,
  });

  factory LegalDocumentScreen.privacyPolicy() {
    return const LegalDocumentScreen(
      title: 'Privacy Policy',
      sections: [
        (
          heading: 'Information we use',
          body:
              'ViesMFix uses account, preference, playback, and support information to provide the services you request. We do not sell personal information.',
        ),
        (
          heading: 'Your controls',
          body:
              'You can manage notification preferences, account settings, watch history, and feedback from within the app. You can also request account deletion through support.',
        ),
        (
          heading: 'Service providers',
          body:
              'Authorized providers may process authentication, metadata, video delivery, analytics, and support requests on our behalf. Provider access is limited to the service they provide.',
        ),
        (
          heading: 'Contact',
          body:
              'Use Contact Admin in your profile to ask privacy questions or request changes to your information.',
        ),
      ],
    );
  }

  factory LegalDocumentScreen.termsOfService() {
    return const LegalDocumentScreen(
      title: 'Terms of Service',
      sections: [
        (
          heading: 'Authorized content',
          body:
              'Use ViesMFix only to access content that you are authorized to view. Do not copy, redistribute, or attempt to bypass access controls.',
        ),
        (
          heading: 'Accounts',
          body:
              'Keep your account credentials private and provide accurate information. You are responsible for activity performed through your account.',
        ),
        (
          heading: 'Availability',
          body:
              'Content, streams, and features may change or become unavailable due to rights, provider, or maintenance requirements.',
        ),
        (
          heading: 'Support',
          body:
              'Report bugs, accessibility needs, and account concerns through Contact Admin so the support team can review them.',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: ListView.separated(
        padding: const EdgeInsets.all(24),
        itemCount: sections.length,
        separatorBuilder: (_, _) => const SizedBox(height: 24),
        itemBuilder: (context, index) {
          final section = sections[index];
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                section.heading,
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                section.body,
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(height: 1.5),
              ),
            ],
          );
        },
      ),
    );
  }
}
