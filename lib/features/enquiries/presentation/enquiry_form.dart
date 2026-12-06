import 'package:flutter/services.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

import '../../../app/app_scope.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/api/api_client.dart';
import '../../../core/dial_codes.dart';
import '../../../core/widgets/searchable_select.dart';
import '../../appointments/slot_picker.dart';
import '../../property_requests/data/property_request.dart';
import '../data/enquiry.dart';
import '../../../core/viewer_time.dart';

/// What the customer entered. The screen that owns the form turns this into a
/// listing request or a business enquiry.
class EnquiryInput {
  const EnquiryInput({
    required this.message,
    required this.contactMethod,
    required this.contact,
    required this.consentAccepted,
    this.requestType = RequestType.enquiry,
    this.preferredSlot,
    this.service,
    this.serviceId,
  });

  final String message;
  final ContactMethod contactMethod;
  final EnquiryContact contact;
  final bool consentAccepted;
  final RequestType requestType;
  final DateTime? preferredSlot;
  final String? service;

  /// A consultation service chosen from the professional's list.
  final String? serviceId;
}

/// The one form through which a customer contacts an advertiser or a
/// directory profile. It always posts to the RightProperty365 API (via
/// [onSubmit]); no phone number or email address is ever shown instead.
///
/// When the customer is signed in, name and email are not asked for: the API
/// uses their profile.
class EnquiryForm extends StatefulWidget {
  const EnquiryForm({
    super.key,
    required this.title,
    required this.subtitle,
    required this.recipientName,
    required this.defaultMessage,
    required this.onSubmit,
    this.showRequestType = false,
    this.services = const [],
    this.submitLabel = 'Send request',
    this.loadSlots,
  });

  final String title;
  final String subtitle;

  /// Named in the consent text and the receipt.
  final String recipientName;
  final String defaultMessage;

  /// Saves the enquiry and returns its receipt. Throws [ApiFailure].
  final Future<EnquiryReceipt> Function(EnquiryInput input) onSubmit;

  /// Listing requests choose a request type (and may pick a viewing slot).
  final bool showRequestType;

  /// Business enquiries may pick one of the recipient's services.
  final List<String> services;
  final String submitLabel;

  /// The professional's offered times, when the form books a viewing or a
  /// consultation (API 0.51.0). Without it, or when none are set, any
  /// preferred time may be asked for.
  final SlotLoader? loadSlots;

  @override
  State<EnquiryForm> createState() => _EnquiryFormState();
}

class _EnquiryFormState extends State<EnquiryForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _phone = TextEditingController();
  late final _message = TextEditingController(text: widget.defaultMessage);

  /// ISO code of the country whose dialing code goes before the number.
  String _dialCountry = defaultDialCountry;

  RequestType _type = RequestType.enquiry;
  ContactMethod _method = ContactMethod.email;
  String? _service;
  String? _serviceId;
  DateTime? _slot;
  bool _consent = false;
  bool _consentMissing = false;
  bool _sending = false;
  ApiFailure? _failure;
  EnquiryReceipt? _receipt;

  static final _emailPattern = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');
  static final _phonePattern = RegExp(r'^\+[1-9][0-9]{6,14}$');

  @override
  void dispose() {
    for (final controller in [_name, _email, _phone, _message]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// A problem the API reported for [field], phrased with the control's label.
  String? _apiError(String field, String label) {
    final problem = _failure?.fields[field];
    return problem == null ? null : '$label $problem';
  }

  Future<void> _pickSlot() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      firstDate: now,
      lastDate: now.add(const Duration(days: 90)),
      initialDate: _slot ?? now.add(const Duration(days: 1)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(
        _slot ?? DateTime(now.year, now.month, now.day, 10),
      ),
    );
    if (time == null) return;
    setState(
      () => _slot = DateTime(
        date.year,
        date.month,
        date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _submit(bool signedIn) async {
    final valid = _form.currentState!.validate();
    setState(() => _consentMissing = !_consent);
    if (!valid || !_consent) return;

    setState(() {
      _sending = true;
      _failure = null;
    });

    final input = EnquiryInput(
      requestType: _type,
      preferredSlot: _slot,
      service: _service,
      serviceId: _type == RequestType.consultationRequest ? _serviceId : null,
      message: _message.text,
      contactMethod: _method,
      contact: EnquiryContact(
        name: signedIn ? null : _name.text,
        email: signedIn ? null : _email.text,
        phone: toE164(_dialCountry, _phone.text),
      ),
      consentAccepted: _consent,
    );

    try {
      final receipt = await widget.onSubmit(input);
      if (!mounted) return;
      setState(() => _receipt = receipt);
    } on ApiFailure catch (failure) {
      if (!mounted) return;
      setState(() => _failure = failure);
      // Re-run validators so API field errors appear under their controls.
      _form.currentState!.validate();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final receipt = _receipt;
    if (receipt != null) {
      return _Receipt(receipt: receipt, recipient: widget.recipientName);
    }

    final auth = AppScope.of(context).auth;
    return ListenableBuilder(
      listenable: auth,
      builder: (context, _) => _buildForm(context, auth.user?.name),
    );
  }

  /// Any date and time, when no offered times exist.
  Widget _freeTime(AppColors c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      OutlinedButton.icon(
        key: const Key('free-time'),
        onPressed: _pickSlot,
        icon: const Icon(Icons.event_outlined),
        label: Text(
          _slot == null
              ? 'Choose a preferred date and time (optional)'
              : ViewerTime.format(DateFormat('EEE d MMM y, HH:mm'), _slot!),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: Space.x1, left: Space.x3),
        child: Text(
          _apiError('preferred_slot_utc', 'The preferred time') ?? 'In your local time. They will confirm it or suggest another time.',
          style: TextStyle(
            fontSize: 14,
            color: _failure?.fields['preferred_slot_utc'] == null
                ? c.muted
                : c.danger,
          ),
        ),
      ),
    ],
  );

  Widget _buildForm(BuildContext context, String? signedInName) {
    final signedIn = signedInName != null;
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    const gap = SizedBox(height: Space.x4);

    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.title, style: text.titleLarge),
          Text(widget.subtitle, style: text.bodyMedium),
          const SizedBox(height: Space.x6),
          if (widget.showRequestType) ...[
            SearchableSelectField<RequestType>(
              key: const Key('request-type'),
              label: 'What would you like to do?',
              value: _type,
              options: [
                for (final type in RequestType.values)
                  SelectOption(type, type.label),
              ],
              onChanged: (value) => setState(() {
                final next = value ?? RequestType.enquiry;
                // A time offered for a viewing is not one for a consultation.
                if (next != _type) _slot = null;
                _type = next;
              }),
            ),
            if (_type.allowsSlot && widget.loadSlots != null) ...[
              gap,
              SlotPicker(
                load: widget.loadSlots!,
                consultation: _type == RequestType.consultationRequest,
                selected: _slot,
                onSelected: (slot) => setState(() => _slot = slot),
                serviceId: _serviceId,
                onService: (id) => setState(() => _serviceId = id),
                error: _apiError('preferred_slot_utc', 'The chosen time'),
                fallback: _freeTime(c),
              ),
            ] else if (_type.allowsSlot) ...[
              gap,
              _freeTime(c),
            ],
            gap,
          ],
          if (widget.services.isNotEmpty) ...[
            SearchableSelectField<String>(
              key: const Key('service'),
              label: 'Service (optional)',
              value: _service,
              // Clearing the choice means a general enquiry.
              anyLabel: 'General enquiry',
              options: [
                for (final service in widget.services)
                  SelectOption(service, service),
              ],
              onChanged: (value) => setState(() => _service = value),
            ),
            gap,
          ],
          if (signedIn)
            Container(
              padding: const EdgeInsets.all(Space.x3),
              decoration: BoxDecoration(
                color: c.primarySoft,
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Text(
                'Sending as $signedInName. Your account name and email are used.',
                style: TextStyle(fontSize: 14, color: c.primaryInk),
              ),
            )
          else ...[
            TextFormField(
              key: const Key('name'),
              controller: _name,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.words,
              autofillHints: const [AutofillHints.name],
              maxLength: 120,
              decoration: const InputDecoration(
                labelText: 'Full name',
                counterText: '',
              ),
              validator: (value) => (value ?? '').trim().isEmpty
                  ? 'Enter your full name'
                  : _apiError('guest_contact.name', 'Full name'),
            ),
            gap,
            TextFormField(
              key: const Key('email'),
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.email],
              decoration: const InputDecoration(labelText: 'Email address'),
              validator: (value) =>
                  !_emailPattern.hasMatch((value ?? '').trim())
                  ? 'Enter a valid email address'
                  : _apiError('guest_contact.email', 'Email address'),
            ),
          ],
          gap,
          SearchableSelectField<ContactMethod>(
            key: const Key('contact-method'),
            label: 'How should they reply?',
            value: _method,
            options: [
              for (final method in ContactMethod.values)
                SelectOption(method, method.label),
            ],
            onChanged: (value) =>
                setState(() => _method = value ?? ContactMethod.email),
          ),
          gap,
          // The country's flag and dialing code, then the number as it is
          // dialled at home. The API gets one E.164 number (see [toE164]).
          // With large text the code sits above the number, so the number
          // keeps the full width to type in.
          _PhoneRow(
            stacked: MediaQuery.textScalerOf(context).scale(10) > 13,
            children: [
              _DialCodeButton(
                country: _dialCountry,
                onPicked: (iso) => setState(() => _dialCountry = iso),
              ),
              TextFormField(
                key: const Key('phone'),
                controller: _phone,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                autofillHints: const [AutofillHints.telephoneNumberNational],
                decoration: InputDecoration(
                  labelText: _method.needsPhone
                      ? 'Phone number'
                      : 'Phone number (optional)',
                  helperText:
                      'Choose your country, then type your number, for '
                      'example 077 123 4567.',
                  helperMaxLines: 4,
                  errorMaxLines: 4,
                ),
                validator: (value) {
                  final phone = toE164(_dialCountry, value);
                  if (phone == null) {
                    return _method.needsPhone
                        ? 'Enter a phone number so they can reach you by ${_method.label.toLowerCase()}'
                        : null;
                  }
                  if (!_phonePattern.hasMatch(phone)) {
                    return 'Enter a valid phone number, for example 077 123 4567';
                  }
                  return _apiError('guest_contact.phone', 'Phone number');
                },
              ),
            ],
          ),
          gap,
          TextFormField(
            key: const Key('message'),
            controller: _message,
            minLines: 4,
            maxLines: 8,
            maxLength: 2000,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Message',
              alignLabelWithHint: true,
            ),
            validator: (value) => (value ?? '').trim().isEmpty
                ? 'Write a short message'
                : _apiError('message', 'The message'),
          ),
          const SizedBox(height: Space.x2),
          CheckboxListTile(
            key: const Key('consent'),
            value: _consent,
            onChanged: (value) => setState(() {
              _consent = value ?? false;
              if (_consent) _consentMissing = false;
            }),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
            title: Text(
              'I agree that RightProperty365 may share these details with '
              '${widget.recipientName} so they can answer this request.',
              style: text.bodyMedium,
            ),
            subtitle: _consentMissing
                ? Text(
                    'Tick the box to send your request',
                    style: TextStyle(fontSize: 14, color: c.danger),
                  )
                : null,
          ),
          if (_failure != null) ...[
            gap,
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.all(Space.x3),
                decoration: BoxDecoration(
                  color: c.dangerSoft,
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _failure!.fields.isEmpty
                          ? _failure!.message
                          : 'Check the highlighted fields and try again.',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: c.danger,
                      ),
                    ),
                    if (_failure!.traceId != null)
                      Text(
                        'Support reference: ${_failure!.traceId}',
                        style: TextStyle(fontSize: 12, color: c.danger),
                      ),
                  ],
                ),
              ),
            ),
          ],
          const SizedBox(height: Space.x5),
          FilledButton(
            key: const Key('submit'),
            onPressed: _sending ? null : () => _submit(signedIn),
            child: Text(_sending ? 'Sending…' : widget.submitLabel),
          ),
        ],
      ),
    );
  }
}

/// The dialing code and the number: side by side, or with the code above
/// the number when [stacked].
class _PhoneRow extends StatelessWidget {
  const _PhoneRow({required this.stacked, required this.children});

  final bool stacked;

  /// The dialing code button, then the number field.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final [code, number] = children;
    if (stacked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(alignment: AlignmentDirectional.centerStart, child: code),
          const SizedBox(height: Space.x2),
          number,
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        code,
        const SizedBox(width: Space.x2),
        Expanded(child: number),
      ],
    );
  }
}

/// The flag and dialing code in front of the phone number. Opens a
/// searchable list of every country: flag, dialing code and name, found by
/// name, ISO code or dialing code.
class _DialCodeButton extends StatelessWidget {
  const _DialCodeButton({required this.country, required this.onPicked});

  /// ISO code of the country shown.
  final String country;
  final ValueChanged<String> onPicked;

  @override
  Widget build(BuildContext context) {
    final current =
        dialCountryOf(country) ?? dialCountryOf(defaultDialCountry)!;

    Future<void> open() async {
      final picked = await showSelectSheet<String>(
        context,
        title: 'Country dialing code',
        selected: current.iso,
        options: [
          for (final c in dialCountries)
            SelectOption(
              c.iso,
              '${flagEmoji(c.iso)}  +${c.dial}  ${c.name}',
              keywords: '${c.iso} ${c.dial}',
            ),
        ],
      );
      if (picked != null) onPicked(picked);
    }

    return Semantics(
      button: true,
      label: 'Country dialing code, ${current.name}, plus ${current.dial}',
      excludeSemantics: true,
      child: InkWell(
        key: const Key('phone-country'),
        onTap: open,
        borderRadius: BorderRadius.circular(Radii.md),
        child: IntrinsicWidth(
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'Code'),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '${flagEmoji(current.iso)} +${current.dial}',
                  style: Theme.of(context).textTheme.bodyLarge,
                ),
                const Icon(Icons.arrow_drop_down),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Receipt extends StatelessWidget {
  const _Receipt({required this.receipt, required this.recipient});

  final EnquiryReceipt receipt;
  final String recipient;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final text = Theme.of(context).textTheme;
    // A live region, so screen readers announce the receipt when it appears.
    return Semantics(
      liveRegion: true,
      container: true,
      child: Container(
        padding: const EdgeInsets.all(Space.x5),
        decoration: BoxDecoration(
          color: c.successSoft,
          borderRadius: BorderRadius.circular(Radii.lg),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                ExcludeSemantics(
                  child: Icon(Icons.check_circle_outline, color: c.success),
                ),
                const SizedBox(width: Space.x2),
                Expanded(
                  child: Text(
                    'Request received',
                    style: text.titleMedium?.copyWith(color: c.success),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.x3),
            // "Received" is all the system knows. Never say delivered or read.
            Text(
              'We have saved your request and are passing it to $recipient. '
              'Keep this reference in case you need to follow up:',
              style: text.bodyLarge,
            ),
            const SizedBox(height: Space.x3),
            Row(
              children: [
                Expanded(
                  child: SelectableText(
                    receipt.reference,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: c.ink,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Copy reference',
                  icon: const Icon(Icons.copy_outlined),
                  onPressed: () async {
                    await Clipboard.setData(
                      ClipboardData(text: receipt.reference),
                    );
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Reference copied')),
                    );
                  },
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
