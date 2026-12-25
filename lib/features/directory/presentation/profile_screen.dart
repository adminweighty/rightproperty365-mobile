import 'package:go_router/go_router.dart';

import '../../developments/development_screens.dart';

import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/router.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/terminology.dart';
import '../../../core/widgets/async_view.dart';
import '../../../core/widgets/badge.dart';
import '../../../core/widgets/brand.dart';
import '../../enquiries/presentation/enquiry_form.dart';
import '../../listings/presentation/widgets/listing_card.dart';
import '../data/business_enquiry_repository.dart';
import '../data/directory_repository.dart';
import '../../analytics/analytics_tracker.dart';
import '../data/profile.dart';
import 'reviews_widgets.dart';
import 'widgets/profile_widgets.dart';
import '../../legal/privacy_notice.dart';

const _notFound = MessageView(
  icon: Icons.person_search_outlined,
  title: 'We could not find that profile',
  body: 'It may have been removed. Go back and choose another.',
);

/// A directory profile: about, services, areas, team and listings. Contact is
/// by enquiry only; no phone number or email address is shown.
class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, required this.kind, required this.slug});

  final DirectoryKind? kind;
  final String slug;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  Future<ProfileDetail?>? _detail;

  Future<ProfileDetail?> _load() {
    final kind = widget.kind;
    return kind == null
        ? Future.value()
        : AppScope.of(context).directory.find(kind, widget.slug);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= _load();
  }

  @override
  void didUpdateWidget(covariant ProfileScreen old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind || old.slug != widget.slug) _detail = _load();
  }

  @override
  Widget build(BuildContext context) {
    final singular = directoryTitles[widget.kind?.slug]?.singular;
    return FutureBuilder<ProfileDetail?>(
      future: _detail,
      builder: (context, snapshot) {
        final detail = snapshot.data;
        if (detail != null) return _page(context, detail);
        return Scaffold(
          appBar: AppBar(title: singular == null ? null : Text(singular)),
          body: AsyncView<ProfileDetail?>(
            future: _detail!,
            onRetry: () => setState(() {
              _detail = _load();
            }),
            builder: (_, _) => _notFound,
          ),
        );
      },
    );
  }

  Widget _page(BuildContext context, ProfileDetail detail) {
    final profile = detail.profile;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    final agents = detail.agents;
    final agency = profile.agency;
    final listings = detail.listings;

    return Scaffold(
      appBar: AppBar(
        title: Text(directoryTitles[profile.kind.slug]?.singular ?? 'Profile'),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.x4,
            Space.x2,
            Space.x4,
            Space.x3,
          ),
          child: FilledButton(
            onPressed: () => context.push(Routes.profileEnquiry(profile)),
            child: Text('Send an enquiry to ${profile.name}'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(Space.x4),
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProfileAvatar(profile, size: 64),
              const SizedBox(width: Space.x4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Semantics(
                      header: true,
                      child: Text(profile.name, style: text.headlineSmall),
                    ),
                    Text(
                      [
                        profile.role,
                        profile.city,
                        if (profile.since != null) 'Since ${profile.since}',
                      ].join(' · '),
                      style: text.bodyMedium,
                    ),
                    const SizedBox(height: Space.x2),
                    Wrap(
                      spacing: Space.x2,
                      runSpacing: Space.x1,
                      children: [
                        if (profile.sponsored) const SponsoredBadge(),
                        if (profile.verified) const VerifiedBadge(),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.x4),
          Text(profile.tagline, style: text.bodyLarge),
          if (agency != null) ...[
            const SizedBox(height: Space.x3),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => context.push(Routes.profileRef(agency)),
                icon: const Icon(Icons.business_outlined),
                label: Text('${Terms.independentAgent} at ${agency.name}'),
              ),
            ),
          ],
          const SizedBox(height: Space.x6),
          const SectionHeading('About'),
          const SizedBox(height: Space.x3),
          Text(profile.about, style: text.bodyLarge?.copyWith(color: c.muted)),
          const SizedBox(height: Space.x6),
          const SectionHeading('Services'),
          const SizedBox(height: Space.x3),
          if (profile.offerings.isNotEmpty)
            for (final offering in profile.offerings)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(offering.name, style: text.titleMedium),
                    Text(offering.description, style: text.bodyMedium),
                  ],
                ),
              )
          else
            for (final service in profile.services)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.x1),
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: Icon(Icons.check, size: 18, color: c.primaryInk),
                    ),
                    const SizedBox(width: Space.x2),
                    Expanded(child: Text(service, style: text.bodyLarge)),
                  ],
                ),
              ),
          const SizedBox(height: Space.x6),
          const SectionHeading('Areas covered'),
          const SizedBox(height: Space.x3),
          Wrap(
            spacing: Space.x2,
            runSpacing: Space.x2,
            children: [for (final area in profile.areas) AppBadge(area)],
          ),
          if (profile.kind == DirectoryKind.developers)
            DeveloperProjectsSection(slug: profile.slug),
          if (profile.kind == DirectoryKind.serviceProviders)
            ProfileReviewsSection(
              kind: profile.kind.slug,
              slug: profile.slug,
              name: profile.name,
            ),
          if (agents.isNotEmpty) ...[
            const SizedBox(height: Space.x6),
            const SectionHeading(Terms.independentAgents),
            const SizedBox(height: Space.x3),
            for (final agent in agents)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x3),
                child: BrandCard(
                  key: Key('profile-agent-${agent.slug}'),
                  onTap: () => context.push(Routes.profileRef(agent)),
                  semanticLabel: [
                    agent.name,
                    if (agent.verified) 'Verified',
                    'View profile',
                  ].join(', '),
                  child: Padding(
                    padding: const EdgeInsets.all(Space.x4),
                    child: Row(
                      children: [
                        ProfileAvatar.named(
                          name: agent.name,
                          logoUrl: agent.logoUrl,
                          size: 44,
                        ),
                        const SizedBox(width: Space.x3),
                        Expanded(
                          child: Text(agent.name, style: text.titleMedium),
                        ),
                        if (agent.verified) const VerifiedBadge(),
                        Icon(Icons.chevron_right, color: c.subtle),
                      ],
                    ),
                  ),
                ),
              ),
          ],
          if (listings.isNotEmpty) ...[
            const SizedBox(height: Space.x3),
            const SectionHeading('Properties'),
            const SizedBox(height: Space.x3),
            for (final listing in listings)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.x4),
                child: ListingCard(
                  listing: listing,
                  heroScope: 'profile-${profile.slug}',
                  placement: AnalyticsPlacement.rail,
                  onTap: () => context.push(
                    Routes.listing(
                      listing.slug,
                      heroScope: 'profile-${profile.slug}',
                    ),
                  ),
                ),
              ),
          ],
        ],
      ),
    );
  }
}

/// The enquiry form for a profile. Posts to POST /v1/business-enquiries.
class ProfileEnquiryScreen extends StatefulWidget {
  const ProfileEnquiryScreen({
    super.key,
    required this.kind,
    required this.slug,
  });

  final DirectoryKind? kind;
  final String slug;

  @override
  State<ProfileEnquiryScreen> createState() => _ProfileEnquiryScreenState();
}

class _ProfileEnquiryScreenState extends State<ProfileEnquiryScreen> {
  Future<ProfileDetail?>? _detail;

  Future<ProfileDetail?> _load() {
    final kind = widget.kind;
    return kind == null
        ? Future.value()
        : AppScope.of(context).directory.find(kind, widget.slug);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _detail ??= _load();
  }

  @override
  void didUpdateWidget(covariant ProfileEnquiryScreen old) {
    super.didUpdateWidget(old);
    if (old.kind != widget.kind || old.slug != widget.slug) _detail = _load();
  }

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Send an enquiry')),
      body: AsyncView<ProfileDetail?>(
        future: _detail!,
        onRetry: () => setState(() {
          _detail = _load();
        }),
        builder: (context, detail) => _form(services, detail?.profile),
      ),
    );
  }

  Widget _form(AppServices services, Profile? profile) => profile == null
      ? _notFound
      : SingleChildScrollView(
          padding: const EdgeInsets.all(Space.x4),
          child: EnquiryForm(
            title: profile.name,
            subtitle: '${profile.role} · ${profile.city}',
            recipientName: profile.name,
            defaultMessage: 'Hello, I would like to ask about your services.',
            services: profile.services,
            submitLabel: 'Send enquiry',
            onSubmit: (input) async {
              final receipt = await services.businessEnquiries.submit(
                BusinessEnquiryDraft(
                  recipient: profile,
                  service: input.service,
                  message: input.message,
                  contactMethod: input.contactMethod,
                  contact: input.contact,
                  consentAccepted: input.consentAccepted,
                  privacyVersion: PrivacyNotice.version,
                ),
              );
              // Kept on this phone so the reference can be found again.
              await services.activity.recordRequest(
                receipt: receipt,
                title: input.service ?? 'Enquiry',
                recipient: profile.name,
                route: Routes.profile(profile),
              );
              return receipt;
            },
          ),
        );
}
