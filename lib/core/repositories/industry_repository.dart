import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;
import 'package:latlong2/latlong.dart';

import '../../features/support/api_requests.dart';
import '../../features/support/support.dart';
import '../config/app_config.dart';
import '../models/industry_models.dart';
import '../models/order_transporter.dart';
import '../models/payment_models.dart';
import '../models/place.dart';
import '../models/quotation_models.dart';
import '../models/shipment_model.dart';
import 'sample_industry_repository.dart';
import 'supabase_industry_repository.dart';
import '../errors/error_report.dart';

/// Where the Industry app gets and saves everything. Screens use only this,
/// so sample data can be swapped for the backend without touching them.
IndustryRepository industryRepository = AppConfig.useSampleData
    ? SampleIndustryRepository()
    : SupabaseIndustryRepository(Supabase.instance.client);

/// Tells open screens to refresh after a booking, payment or similar change.
final ValueNotifier<int> industryDataChanged = ValueNotifier(0);

const int kPageSize = 20;

/// Lists are always read one page at a time, continuing after the last row
/// seen. A company may have many thousands of bookings.
class PageCursor {
  final DateTime at;
  final String id;
  const PageCursor(this.at, this.id);
}

class PageOf<T> {
  final List<T> items;

  /// Null on the last page.
  final PageCursor? next;
  const PageOf(this.items, this.next);
}

enum ShipmentGroup { all, active, delivered, cancelled }

enum InvoiceFilter { all, unpaid, overdue, paid }

/// The last five are the kinds of notification, named as the server names them.
enum NoticeFilter { all, unread, booking, tracking, delivery, billing, support }

/// A booking the server has checked, valid until [expiresAt]. It has no price:
/// FLEET1 adds that later.
class BookingQuote {
  final String id;
  final DateTime expiresAt;
  const BookingQuote(this.id, this.expiresAt);
}

/// Totals calculated by the server, never by downloading every booking.
class DashboardSummary {
  final int total, active, inTransit, delivered, pending, unread;
  final int toPay, overdue;

  /// Money paid too much, kept for the next bill.
  final int credit;
  const DashboardSummary({
    this.total = 0,
    this.active = 0,
    this.inTransit = 0,
    this.delivered = 0,
    this.pending = 0,
    this.unread = 0,
    this.toPay = 0,
    this.overdue = 0,
    this.credit = 0,
  });
}

/// A refusal the user can act on. [message] is safe to show.
class RepositoryException implements Exception {
  static const quoteExpired = 'QUOTE_EXPIRED';
  static const overWeight = 'OVER_WEIGHT';
  static const profileIncomplete = 'PROFILE_INCOMPLETE';
  static const changed = 'CHANGED';
  static const invalidStatus = 'INVALID_STATUS';
  static const noReport = 'NO_REPORT';
  final String code, message;
  const RepositoryException(this.code, this.message);
  @override
  String toString() => message;
}

/// What a page tells the person. A fault that nobody wrote down yet, such as an
/// answer the app cannot read, is written down here.
String errorMessage(Object error) {
  noteError(error);
  return switch (error) {
    RepositoryException() => error.message,
    Error() || FormatException() => ErrorReporter.plain,
    _ => 'Could not reach FLEET1. Check your internet and try again.',
  };
}

abstract interface class IndustryRepository {
  /// Questions to FLEET1 and the answers.
  SupportDesk get support;

  /// What the company's own system sent to the order API.
  ApiDesk get orderApi;

  Future<BookingQuote> quoteBooking(Map<String, dynamic> booking);

  /// [key] is made once per booking and reused on every retry, so a double
  /// tap or a lost reply can never create a second booking.
  Future<ShipmentModel> createBooking(String quoteId, String key);

  /// Changes a booking until a transporter has it. The server refuses when it
  /// was changed by somebody else after [seen] was read.
  Future<ShipmentModel> editBooking(
    ShipmentModel seen,
    String quoteId,
    String key,
  );

  Future<PageOf<ShipmentModel>> listShipments({
    ShipmentGroup group = ShipmentGroup.all,
    String search = '',
    PageCursor? after,
    int limit = kPageSize,
  });
  Future<DashboardSummary> dashboardSummary();
  Future<ShipmentModel?> getShipment(String id);
  Future<List<StatusUpdate>> getStatusUpdates(String shipmentId);
  Future<List<PackageTag>> getTags(String shipmentId);
  Future<DeliveryProof?> getProof(String shipmentId);

  /// What was damaged before loading, oldest first. Mostly nothing.
  Future<List<DamageReport>> getDamageReports(String shipmentId);

  /// Sends this person's notifications to the phone with [token], or stops.
  Future<void> savePushPhone(String token);
  Future<void> forgetPushPhone(String token);

  /// The code that the receiver tells the driver. Null when none works now, or
  /// when this person may only look.
  Future<DeliveryCode?> getDeliveryCode(String shipmentId);

  /// The driver's delivery photo, from [DeliveryProof.photoPath].
  Future<Uint8List> proofPhoto(String path);

  /// One of [DamageReport.photos].
  Future<Uint8List> damagePhoto(String path);

  /// Fires when a transporter or driver changes the shipment. Used only for
  /// the one shipment that is open on screen.
  Stream<void> shipmentChanges(String id);

  /// Position of the truck while it carries the shipment. Errors do not end it.
  Stream<TruckPosition> watchTruck(ShipmentModel shipment);

  /// Which transporter has how many of the company's orders, most first.
  Future<List<OrderTransporter>> listOrderTransporters();

  /// [state] null means all. [search] works from 3 letters.
  Future<PageOf<TransporterOrder>> listTransporterOrders(
    String transporterId, {
    OrderState? state,
    String search = '',
    PageCursor? after,
  });

  /// All trucks that carry the company's goods, in one question every few
  /// seconds. Errors do not end it.
  Stream<List<OrderTruck>> watchOrderTrucks();

  // Google Maps, always through the server, which keeps the key and the limits.
  /// [session] is one random id per search, from first letter to chosen place:
  /// Google then charges them as one.
  Future<List<PlaceMatch>> searchPlaces(String text, String session);
  Future<PickedPlace> getPlace(String id, String session);

  /// From pickup to delivery, or [fromTruck]: from where the truck is now to
  /// its next stop.
  Future<RoadRoute> roadRoute(String shipmentId, {bool fromTruck = false});

  /// Where the truck has really driven for this shipment, oldest first.
  Future<List<LatLng>> roadTaken(String shipmentId);

  /// [search] is part of the invoice number or booking ID.
  Future<PageOf<Invoice>> listInvoices({
    InvoiceFilter filter = InvoiceFilter.all,
    String search = '',
    PageCursor? after,
  });

  /// [search] is part of the invoice number or payment reference.
  /// [days]: only payments of the last so many days.
  Future<PageOf<Payment>> listPayments({
    String search = '',
    int? days,
    PageCursor? after,
  });
  Future<Invoice?> getInvoice(String id);
  Future<Invoice?> getInvoiceForShipment(String shipmentId);

  /// The quotation in force between this company and FLEET1, or null.
  Future<CompanyQuotation?> getQuotation();

  /// Its PDF, from [CompanyQuotation.filePath].
  Future<Uint8List> quotationPdf(String path);

  /// Bank details, amount and reference for paying these bills together.
  Future<PaymentDetails> paymentDetails(List<String> invoiceIds);

  /// Tells FLEET1 the bank reference (UTR) of a transfer. This never marks a
  /// bill as paid. [key] is reused when the same report is sent again.
  Future<void> reportPayment(
    List<String> invoiceIds, {
    required String utr,
    required int amount,
    required String key,
  });

  Future<PageOf<AppNotification>> listNotifications({
    NoticeFilter filter = NoticeFilter.all,
    String search = '',
    PageCursor? after,
  });

  /// Marks one notification read, or all of them when [id] is null.
  Future<void> markRead([String? id]);

  Future<List<SavedLocation>> listLocations();

  /// Adds the location, or replaces the one with the same id.
  Future<void> saveLocation(SavedLocation location);
  Future<void> deleteLocation(String id);

  Future<List<TeamMember>> listMembers();

  /// They sign in with [email], with [phone] (ten digits), or with either.
  /// Empty means not given.
  Future<void> inviteMember({
    required String email,
    String phone = '',
    required String fullName,
    required TeamRole role,
    required String key,
  });
  Future<void> setMemberRole(String userId, TeamRole role, String key);

  /// The ten digits [userId] signs in with. Null takes the number away.
  Future<void> setMemberPhone(String userId, String? phone, String key);
  Future<void> removeMember(String userId, String key);
}
