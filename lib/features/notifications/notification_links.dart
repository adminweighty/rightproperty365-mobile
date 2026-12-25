import 'package:go_router/go_router.dart';

import '../../app/app_scope.dart';
import '../../app/router.dart';
import '../../core/api/api_client.dart';
import '../../core/config.dart';
import '../contacts/contacts_repository.dart' show ContactBook;
import '../contacts/contacts_screens.dart' show contactBooks;
import '../listings/data/listing.dart' show DealType;
import '../saved/saved_searches_screen.dart' show savedSearchRoute;

/// Where a notification's link leads.
sealed class LinkTarget {
  const LinkTarget();
}

/// A screen in the app. [replace] is for the bottom-bar sections, which are
/// gone to rather than pushed.
class InApp extends LinkTarget {
  const InApp(this.location, {this.extra, this.replace = false});

  final String location;
  final Object? extra;
  final bool replace;
}

/// An account or work page the app does not have (application forms, a new
/// listing), opened on the website, which checks sign-in and ownership
/// itself.
class OnWebsite extends LinkTarget {
  const OnWebsite(this.url);

  final Uri url;
}

/// Maps a website path (a notification's link, or a link opened from an
/// email or a web page, see [webLinkRedirect]) to the app's own screen, or
/// to the website when it is an account or work page the app has not got.
/// Any other path the app has no screen for (an announcement's `/pricing`,
/// say), and anything that is not a relative path, opens the notification
/// centre instead: links are never followed off-site.
Future<LinkTarget> resolveNotificationLink(
  String link,
  AppServices services,
) async {
  final uri = Uri.tryParse(link);
  if (uri == null ||
      uri.hasScheme ||
      uri.hasAuthority ||
      !link.startsWith('/')) {
    return const InApp(Routes.notifications);
  }
  final website = OnWebsite(Uri.parse('${AppConfig.webBaseUrl}$link'));
  final s = uri.pathSegments.where((p) => p.isNotEmpty).toList();
  String? at(int i) => i < s.length ? s[i] : null;

  Future<List<ContactBook>?> books() async {
    try {
      return contactBooks(await services.workspace.load(), services.auth.user);
    } on ApiFailure {
      return null;
    }
  }

  switch ((at(0), at(1), s.length)) {
    // Public pages: a new listing (API 0.65.0) and where an administrator's
    // announcement may lead.
    case (null, _, _):
      return const InApp(Routes.home, replace: true);
    case ('listings', _, 1):
      return InApp(
        Routes.search(
          deal: switch (uri.queryParameters['deal']) {
            'sale' => DealType.sale,
            'rent' => DealType.rent,
            _ => null,
          },
        ),
        replace: true,
      );
    case ('listings', final String slug, 2):
      return InApp(Routes.listing(slug, heroScope: 'notification'));
    case ('directory', _, 1):
      return const InApp(Routes.directory, replace: true);
    case ('directory', final String kind, 2):
      return InApp('/profiles/$kind');
    case ('directory', final String kind, 3):
      return InApp('/profiles/$kind/${s[2]}');
    case ('tradesmen', _, 1):
    case ('venues', _, 1):
      // The same paths and filters as the website's.
      return InApp(
        Uri(
          path: '/${s[0]}',
          queryParameters: uri.queryParameters.isEmpty
              ? null
              : uri.queryParameters,
        ).toString(),
      );
    case ('agent', 'requests', 3):
      return InApp(Routes.lead(s[2]));
    case ('agent', 'requests', 2):
      return const InApp(Routes.inbox);
    case ('agent', 'availability', _):
      return const InApp(Routes.availability);
    case ('agent', 'appointments', _):
      return const InApp(Routes.receivedAppointments);
    case ('account', 'appointments', _):
      return const InApp('${Routes.activity}?tab=viewings', replace: true);
    // A developer's own projects.
    case ('agent', 'developments', _):
      return const InApp(Routes.myDevelopments);
    // An organisation's application forms.
    case ('agent', 'forms', _):
      return const InApp(Routes.forms);
    case ('agent', 'applications', final n):
      final all = await books();
      if (all == null) return website;
      if (n == 3) {
        // The link has no organisation: find the one that has it.
        for (final book in all) {
          try {
            await services.agentApplications.get(book.id, s[2]);
            return InApp(Routes.receivedApplication(book.id, s[2]));
          } on ApiFailure catch (failure) {
            if (failure.status != 404 && failure.status != 403) break;
          }
        }
      }
      return InApp(Routes.receivedApplications, extra: all);
    case ('account', 'applications', 3):
      return InApp(Routes.myApplication(s[2]));
    case ('account', 'applications', _):
      return const InApp('${Routes.activity}?tab=applications', replace: true);
    case ('agent', 'venue-bookings', _):
      final all = await books();
      return all == null
          ? website
          : InApp(Routes.hostedVenueBookings, extra: all);
    // Booking emails sent before API 0.39.0 linked /account/hourly-bookings.
    case ('account', 'venue-bookings' || 'hourly-bookings', _):
      return const InApp('${Routes.activity}?tab=bookings', replace: true);
    case ('agent', 'maintenance', 3):
      final all = await books();
      if (all == null) return website;
      // The link has no organisation: find the one that has it.
      for (final book in all) {
        try {
          await services.maintenance.get(book.id, s[2]);
          return InApp(Routes.maintenanceRequest(book.id, s[2]), extra: book);
        } on ApiFailure catch (failure) {
          if (failure.status != 404 && failure.status != 403) break;
        }
      }
      return InApp(Routes.maintenance, extra: all);
    case ('agent', 'maintenance', _):
      final all = await books();
      return all == null ? website : InApp(Routes.maintenance, extra: all);
    case ('account', 'tenancies', _):
      return const InApp('${Routes.activity}?tab=tenancy', replace: true);
    case ('agent', 'reviews', _):
      return const InApp('${Routes.reviews}?tab=received');
    case ('account', 'reviews', _):
      return const InApp(Routes.reviews);
    case ('account', 'notification-preferences', _):
      return const InApp(Routes.notificationPreferences);
    case ('account', 'saved', _):
      return const InApp('${Routes.activity}?tab=saved', replace: true);
    case ('account', 'requests', 3):
      return InApp(Routes.myRequest(s[2]));
    case ('account', 'requests', _):
      return const InApp(Routes.activity, replace: true);
    case ('account', 'signing', _):
      return const InApp(Routes.documentsToSign);
    case ('account', 'signature', _):
      return const InApp(Routes.mySignature);
    case ('account', 'delete', _):
      return const InApp(Routes.deleteAccount);
    // Saved search alerts (API 0.52.0) open the search they are about.
    case ('account', 'saved-searches', 3):
      try {
        final all = await services.savedSearches.list();
        for (final saved in all) {
          if (saved.id == s[2]) return InApp(savedSearchRoute(saved));
        }
      } on ApiFailure {
        // Offline or signed out: the list says why.
      }
      return const InApp(Routes.savedSearches);
    case ('account', 'saved-searches', _):
      return const InApp(Routes.savedSearches);
    case ('account', 'data-export', _):
      return const InApp(Routes.dataExport);
    case ('account', 'security', _):
      return const InApp(Routes.accountSecurity);
    // Role verification: the website's /onboarding and /onboarding/{role}.
    case ('onboarding', null, _):
      return const InApp(Routes.verification);
    case ('onboarding', final String role, 2):
      return InApp(Routes.verificationRole(role));
    // Listing review and expiry notices (API 0.45.0), and the website's
    // pages for adding a listing and its calendar.
    case ('agent', 'listings', 2):
      return const InApp(Routes.myListings);
    case ('agent', 'listings', 3) when s[2] == 'new':
      return const InApp(Routes.newListing);
    case ('agent', 'listings', 3):
      return InApp(Routes.myListing(s[2]));
    case ('agent', 'listings', 4) when s[3] == 'availability':
      return InApp(Routes.listingCalendar(s[2]));
    // Renewal invoices (API 0.47.0) and the subscription: shown in the app.
    // Nothing is paid here; paying opens the website.
    case ('account', 'invoices', 3):
      return InApp(Routes.invoice(s[2]));
    case ('account', 'invoices', _):
      return const InApp(Routes.invoices);
    case ('account', 'subscription' || 'subscriptions', _):
      return const InApp(Routes.subscription);
    case ('pricing', _, _):
      return const InApp(Routes.pricing);
    case ('faq', _, _):
      return InApp(
        uri.hasFragment ? '${Routes.faq}#${uri.fragment}' : Routes.faq,
      );
    case ('verify', _, 1):
      return InApp(Routes.verifyDocument(uri.queryParameters['reference']));
    // Documents sent for signature.
    case ('agent', 'agreements', 2):
      return const InApp(Routes.agreements);
    case ('agent', 'agreements', 3) when s[2] == 'new':
      return const InApp(Routes.agreements);
    case ('agent', 'agreements', 3):
      return InApp(Routes.agreement(s[2]));
    // An organisation's own lease templates.
    case ('agent', 'lease-templates', _):
      return const InApp(Routes.leaseTemplates);
    case ('agent', 'leases', 3):
      return InApp(Routes.lease(s[2]));
    case ('agent', 'leases', 2):
      return const InApp(Routes.leases);
    case ('agent', 'inspections', 3) when s[2] != 'new':
      final all = await books();
      if (all == null) return website;
      for (final book in all) {
        try {
          await services.inspections.get(book.id, s[2]);
          return InApp(Routes.inspection(book.id, s[2]), extra: book);
        } on ApiFailure catch (failure) {
          if (failure.status != 404 && failure.status != 403) break;
        }
      }
      return InApp(Routes.inspections, extra: all);
    case ('agent', 'inspections', 2):
      final all = await books();
      return all == null ? website : InApp(Routes.inspections, extra: all);
    case ('agent', 'tenancies', 3) when s[2] != 'new':
      final all = await books();
      if (all == null) return website;
      for (final book in all) {
        try {
          await services.properties.tenancy(book.id, s[2]);
          return InApp(Routes.tenancy(book.id, s[2]), extra: book);
        } on ApiFailure catch (failure) {
          if (failure.status != 404 && failure.status != 403) break;
        }
      }
      return website;
    case ('agent', 'properties' || 'tenancies' || 'arrears', 2):
      final all = await books();
      return all == null ? website : InApp(Routes.properties, extra: all);
    case ('agent', 'books', 2):
      final all = await books();
      return all == null ? website : InApp(Routes.books, extra: all);
    case ('agent', 'contacts', 2):
      final all = await books();
      return all == null ? website : InApp(Routes.contacts, extra: all);
    case ('agent', 'team', _):
      try {
        final teams = (await services.workspace.load()).teamsToManage;
        return teams.length == 1
            ? InApp(Routes.team(teams.single.id))
            : website;
      } on ApiFailure {
        return website;
      }
    case ('account', 'notifications', _):
      return const InApp(Routes.notifications);
    case ('account', null, _):
      return const InApp(Routes.account, replace: true);
  }
  // Signed-in website pages the app has not got open there; nothing else
  // leaves the app.
  return at(0) == 'account' || at(0) == 'agent'
      ? website
      : const InApp(Routes.notifications);
}

/// Opens a notification's link: the app's screen, or the website.
Future<void> openNotificationLink(
  GoRouter router,
  AppServices services,
  String link,
) async {
  switch (await resolveNotificationLink(link, services)) {
    case InApp(:final location, :final extra, replace: true):
      router.go(location, extra: extra);
    case InApp(:final location, :final extra):
      router.push(location, extra: extra);
    case OnWebsite(:final url):
      await services.openLink(url);
  }
}
