import 'dart:typed_data';

import 'package:flutter/widgets.dart';

import '../core/location.dart';
import '../core/api/offline.dart';
import '../core/calendar.dart';
import '../core/push/push_messaging.dart';
import '../features/activity/activity_store.dart';
import '../features/analytics/analytics_repository.dart';
import '../features/applications/applications_repository.dart';
import '../features/analytics/analytics_tracker.dart';
import '../features/activity/my_requests_repository.dart';
import '../features/appointments/availability.dart';
import '../features/listings/data/listing_reports.dart';
import '../features/saved/saved_searches.dart';
import '../features/auth/data/account_security.dart';
import '../features/auth/data/data_export.dart';
import '../features/auth/data/time_zone.dart';
import '../features/billing/invoices.dart';
import '../features/listings/manage/listing_editor.dart'
    show ListingEditorRepository;
import '../features/listings/manage/listing_extras.dart'
    show ListingExtrasRepository;
import '../features/listings/manage/my_listings.dart';
import '../features/contacts/contacts_repository.dart';
import '../features/appointments/appointment_repository.dart';
import '../features/inbox/lead_repository.dart';
import '../features/ledger/ledger_repository.dart';
import '../features/legal/legal.dart';
import '../features/developments/development.dart';
import '../features/developments/manage/managed_developments.dart'
    show ManagedDevelopmentsRepository;
import '../features/properties/properties_repository.dart';
import '../features/directory/data/reviews_repository.dart';
import '../features/properties/inspection_repository.dart';
import '../features/properties/maintenance_repository.dart';
import '../features/properties/rent_repository.dart';
import '../features/notifications/marketing_repository.dart';
import '../features/notifications/notification_centre.dart';
import '../features/notifications/notifications_repository.dart';
import '../features/onboarding/onboarding.dart' show OnboardingRepository;
import '../core/api/api_client.dart' show ApiClient;
import '../features/applications/form_builder.dart' show FormsRepository;
import '../features/contacts/contacts_tools.dart' show ContactToolsRepository;
import '../features/signing/agreements.dart' show AgreementsRepository;
import '../features/team/team_admin.dart' show TeamAdminRepository;
import '../features/billing/subscription.dart' show MySubscriptionsRepository;
import '../features/directory/data/my_profiles.dart';
import '../features/tradesmen/tradesmen_repository.dart';
import '../features/venues/venue_repository.dart';
import '../features/listings/data/api_listing_repository.dart';
import '../features/listings/data/video_tour.dart';
import '../features/saved/saved_listings.dart';
import '../features/auth/auth_controller.dart';
import '../features/directory/data/business_enquiry_repository.dart';
import '../features/directory/data/directory_repository.dart';
import '../features/inbox/inbox_repository.dart';
import '../features/leases/lease_repository.dart';
import '../features/signing/pdf_pages.dart';
import '../features/signing/signing_repository.dart';
import '../features/team/team_repository.dart';
import '../features/admin/admin_data.dart';
import '../features/portal/portal_data.dart';
import '../features/workspace/workspace.dart';
import '../features/listings/data/listing_repository.dart';
import '../features/property_requests/data/property_request_repository.dart';

/// Everything screens depend on. Built once at start-up (see bootstrap.dart)
/// and replaced by fakes in tests.
class AppServices {
  const AppServices({
    required this.listings,
    required this.directory,
    required this.propertyRequests,
    required this.businessEnquiries,
    required this.auth,
    required this.activity,
    required this.inbox,
    required this.workspace,
    required this.portal,
    required this.adminPortal,
    required this.team,
    required this.leases,
    required this.signing,
    required this.pdf,
    required this.pickSignatureImage,
    required this.myRequests,
    required this.myListings,
    required this.listingEditor,
    required this.listingExtras,
    required this.invoices,
    required this.security,
    required this.availability,
    required this.savedSearches,
    required this.listingReports,
    required this.dataExport,
    required this.timeZone,
    required this.saveFile,
    required this.myAppointments,
    required this.receivedAppointments,
    required this.leads,
    this.push = const NoPushMessaging(),
    required this.saved,
    required this.listingDetails,
    required this.openLink,
    required this.listingSearch,
    required this.analytics,
    required this.contacts,
    required this.myApplications,
    required this.agentApplications,
    required this.pickApplicationFile,
    required this.venues,
    required this.tradesmen,
    required this.myProfiles,
    required this.subscriptions,
    required this.onboarding,
    required this.agreements,
    required this.forms,
    required this.teamAdmin,
    required this.contactTools,
    required this.managedDevelopments,
    required this.api,
    required this.ledger,
    required this.properties,
    required this.rent,
    required this.maintenance,
    required this.inspections,
    required this.reviews,
    required this.connectivity,
    required this.legal,
    required this.developments,
    required this.addToCalendar,
    required this.marketing,
    required this.notifications,
    required this.notificationCentre,
    required this.analyticsReports,
    this.mapTiles,
    this.locate = _noLocation,
  });

  static Future<Located> _noLocation() async =>
      const Located.failed('Location is not available.');

  /// First-party listing statistics: the events this phone sends, and the
  /// reports professionals read.
  final AnalyticsTracker analytics;

  /// Legal documents waiting for acceptance (API 0.43.0).
  final LegalCentre legal;

  /// Development projects (API 0.44.0).
  final DevelopmentsRepository developments;

  /// The agent CRM: contact books of the person's organisations.
  final ContactsRepository contacts;

  /// Applications: the person's own, and those an organisation received.
  final MyApplicationsRepository myApplications;

  /// Hourly bookings of showrooms and venues.
  final VenueRepository venues;

  /// The Tradesmen directory and the person's own listing in it.
  final TradesmenRepository tradesmen;

  /// The directory profiles the person manages, and their logos.
  final MyProfilesRepository myProfiles;

  /// The account's own subscriptions and the price list. View, withdraw
  /// and renew only: choosing a plan and paying are on the website.
  final MySubscriptionsRepository subscriptions;

  /// Role verification: the person's applications and their documents.
  final OnboardingRepository onboarding;

  /// Documents the person sends for signature.
  final AgreementsRepository agreements;

  /// An organisation's application forms.
  final FormsRepository forms;

  /// Branches, join requests and the organisation's activity log.
  final TeamAdminRepository teamAdmin;

  /// Importing, exporting and merging contacts.
  final ContactToolsRepository contactTools;

  /// A developer's own projects.
  final ManagedDevelopmentsRepository managedDevelopments;

  /// The signed-in person's client, for pages that are handed one.
  final ApiClient api;

  /// The organisation's (or direct owner's) own books.
  final LedgerRepository ledger;

  /// Properties, units and tenancies; the tenant's own tenancy.
  final PropertiesRepository properties;

  /// Rent: schedules, receipts, waivers, statements and arrears.
  final RentRepository rent;

  /// Maintenance requests: the manager's and the tenant's.
  final MaintenanceRepository maintenance;

  /// Inspections: the manager's and the tenant's completed reports.
  final InspectionRepository inspections;

  /// Reviews of service providers: published, written, received.
  final ReviewsRepository reviews;

  /// Whether the API was reachable at the last attempt.
  final Connectivity connectivity;

  /// Puts a confirmed appointment or booking in the phone's calendar (the
  /// person confirms it there). False when nothing could take it.
  final Future<bool> Function(CalendarEvent event) addToCalendar;

  /// News and offers: the marketing opt-in (API 0.37.1).
  final MarketingRepository marketing;

  /// The in-app notification centre and preferences (API 0.35.0).
  final NotificationsRepository notifications;

  /// The unread count, and push on this phone.
  final NotificationCentre notificationCentre;
  final AgentApplicationsRepository agentApplications;

  /// A file for an application, from the camera or the phone's files;
  /// null when the person cancels.
  final Future<ChosenFile?> Function({
    required bool camera,
    required List<String> accept,
  })
  pickApplicationFile;
  final AnalyticsRepository analyticsReports;

  /// Listings from the API, for the map.
  final ApiListingSearch listingSearch;

  /// The map's tile source; null means no map anywhere.
  final MapTiles? mapTiles;

  /// The phone's position, for Near me.
  final Locate locate;

  /// What the public listing adds to a listing card (the
  /// video tour).
  final ListingDetailsRepository listingDetails;

  /// Opens a link outside the app (the YouTube app, the browser); false
  /// when nothing on the phone can open it.
  final Future<bool> Function(Uri url) openLink;

  /// The signed-in account's saved properties (hearts and the Saved tab).
  final SavedListings saved;

  /// Push messaging on this device; off when the build has no Firebase
  /// project.
  final PushMessaging push;

  /// The signed-in Property Seeker's own requests and viewings.
  final MyRequestsRepository myRequests;

  /// The listings the person manages, with expiry and relist (API 0.45.0).
  final MyListingsRepository myListings;

  /// Creating and editing a listing, with its photos.
  final ListingEditorRepository listingEditor;

  /// The calendar and stay rules of a short stay, and hire by the hour.
  final ListingExtrasRepository listingExtras;

  /// The payer's renewal invoices, read-only (API 0.47.0).
  final InvoicesRepository invoices;

  /// Password, signed-in devices and email changes (API 0.50.0).
  final AccountSecurityRepository security;

  /// Offered times, the professional's availability and consultation
  /// services (API 0.51.0).
  final AvailabilityRepository availability;

  /// Saved searches and their alerts (API 0.52.0).
  final SavedSearchesRepository savedSearches;

  /// Reporting a listing to the moderators (API 0.54.0).
  final ListingReportsRepository listingReports;

  /// A copy of the person's own data (API 0.55.0).
  final DataExportRepository dataExport;

  /// The person's own time zone for showing times (API 0.62.0).
  final TimeZoneRepository timeZone;

  /// Hands a downloaded file to the phone's "save as" screen; false when
  /// the person cancelled.
  final Future<bool> Function({
    required String name,
    required Uint8List bytes,
    required String mimeType,
  })
  saveFile;
  final MyAppointmentsRepository myAppointments;

  /// The professional side: appointments received and working a request.
  final ReceivedAppointmentsRepository receivedAppointments;
  final LeadRepository leads;

  final WorkspaceRepository workspace;

  /// The professional portal's dashboard and lead funnel.
  final PortalRepository portal;

  /// The administrator portal's dashboard.
  final AdminRepository adminPortal;
  final TeamRepository team;
  final LeaseRepository leases;
  final SigningRepository signing;
  final PdfRenderer pdf;

  /// Asks for a picture of a signature from the photo library; null when the
  /// person cancels.
  final Future<Uint8List?> Function() pickSignatureImage;

  final InboxRepository inbox;

  final ActivityStore activity;
  final ListingRepository listings;
  final DirectoryRepository directory;
  final PropertyRequestRepository propertyRequests;
  final BusinessEnquiryRepository businessEnquiries;
  final AuthController auth;
}

/// Hands [AppServices] to the widget tree.
class AppScope extends InheritedWidget {
  const AppScope({super.key, required this.services, required super.child});

  final AppServices services;

  static AppServices of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.services;

  @override
  bool updateShouldNotify(AppScope oldWidget) => services != oldWidget.services;
}
