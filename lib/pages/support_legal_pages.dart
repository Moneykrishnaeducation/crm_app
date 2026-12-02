part of '../main.dart';

String _supportErrorMessage(Object error, String fallback) {
  // Avoid exposing raw server/internal exception details in the UI.
  return fallback;
}

class BrokerTicketsPage extends StatefulWidget {
  const BrokerTicketsPage({super.key});
  @override
  State<BrokerTicketsPage> createState() => _BrokerTicketsPageState();
}

class _BrokerTicketsPageState extends State<BrokerTicketsPage> {
  String _filter = 'All';
  List<Map<String, dynamic>> _tickets = [];
  bool _loading = true;
  String? _loadError;

  @override
  void initState() { super.initState(); _loadTickets(); }

  Future<void> _loadTickets() async {
    if (mounted) setState(() { _loading = true; _loadError = null; });
    try {
      final rows = await AuthApi.instance.getSupportTickets();
      if (!mounted) return;
      setState(() { _tickets = rows; _loading = false; });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = _supportErrorMessage(
          error,
          'Unable to load support tickets. Please try again.',
        );
        _loading = false;
      });
    }
  }

  String _ticketStatus(Map<String, dynamic> ticket) => (ticket['status'] ?? 'open').toString().toLowerCase();
  String _ticketSubject(Map<String, dynamic> ticket) => (ticket['subject'] ?? 'Support request').toString().replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '');
  String _ticketDepartment(Map<String, dynamic> ticket) {
    final match = RegExp(r'^\[([^\]]+)\]').firstMatch((ticket['subject'] ?? '').toString());
    return match?.group(1) ?? 'General Support';
  }
  String _ticketDateLabel(Map<String, dynamic> ticket) {
    final raw = ticket['updated_at'] ?? ticket['created_at'];
    final date = DateTime.tryParse((raw ?? '').toString())?.toLocal();
    if (date == null) return 'Date unavailable';
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final day = date.day.toString().padLeft(2, '0');
    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';
    return 'Updated $day ${months[date.month - 1]} ${date.year} · $hour:$minute $period';
  }
  List<Map<String, dynamic>> get _visibleTickets {
    final rows = _filter == 'All'
        ? List<Map<String, dynamic>>.from(_tickets)
        : _tickets.where((t) => _ticketStatus(t) == _filter.toLowerCase()).toList();
    DateTime updated(Map<String, dynamic> ticket) =>
        DateTime.tryParse((ticket['updated_at'] ?? ticket['created_at'] ?? '').toString()) ?? DateTime.fromMillisecondsSinceEpoch(0);
    rows.sort((a, b) => updated(b).compareTo(updated(a)));
    return rows;
  }

  void _openTicketDetails(Map<String, dynamic> ticket) async {
    AppHaptics.selectionClick();
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => _LiveTicketDetailsPage(ticket: ticket)));
    if (mounted) _loadTickets();
  }

  Future<void> _openRequestForm() async {
    AppHaptics.selectionClick();
    final created = await showModalBottomSheet<bool>(context: context, isScrollControlled: true, useSafeArea: true, backgroundColor: Colors.transparent, builder: (_) => const _LiveTicketRequestSheet());
    if (created == true && mounted) {
      await _loadTickets();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Support ticket created successfully.')));
    }
  }

  Color _ticketStatusColor(String status) => status == 'closed' ? const Color(0xFF249B72) : status == 'pending' ? const Color(0xFF3989D6) : const Color(0xFFE39A24);

  Widget _ticketCard(Map<String, dynamic> ticket, ThemeData theme) {
    final scheme = theme.colorScheme;
    final status = _ticketStatus(ticket);
    final statusColor = _ticketStatusColor(status);
    final ticketId = (ticket['id'] ?? '').toString();
    return _TicketPressFeedback(
      child: Material(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: () => _openTicketDetails(ticket),
          borderRadius: BorderRadius.circular(16),
          splashColor: scheme.primary.withValues(alpha: .10),
          highlightColor: scheme.primary.withValues(alpha: .045),
          child: Container(
        margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.transparent, borderRadius: BorderRadius.circular(16),
          border: Border.all(color: theme.dividerColor.withValues(alpha: .8))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('TICKET #$ticketId', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: .45))),
            Container(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(color: statusColor.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
              child: Text(status.toUpperCase(), style: TextStyle(color: statusColor, fontSize: 11, fontWeight: FontWeight.w900))),
          ]),
          const SizedBox(height: 9),
          Text(_ticketSubject(ticket), style: TextStyle(color: scheme.onSurface, fontSize: 15, fontWeight: FontWeight.w800, height: 1.35)),
          const SizedBox(height: 9),
          Row(children: [
            Icon(LucideIcons.folder, size: 12, color: scheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Expanded(child: Text(_ticketDepartment(ticket), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11))),

          ]),
          const SizedBox(height: 11),
          Divider(height: 1, color: theme.dividerColor.withValues(alpha: .65)),
          const SizedBox(height: 9),
          Row(children: [
            Icon(LucideIcons.clock3, size: 12, color: scheme.onSurfaceVariant),
            const SizedBox(width: 5),
            Expanded(child: Text(_ticketDateLabel(ticket), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11.5))),
            Icon(LucideIcons.chevronRight, size: 16, color: scheme.onSurfaceVariant),
          ]),
        ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final muted = scheme.onSurfaceVariant;
    final border = theme.dividerColor.withValues(alpha: dark ? .72 : .85);
    final surface = scheme.surface;
    const gold = Color(0xFFFFC533);
    const filters = ['All', 'Open', 'Pending', 'Closed'];

    return Container(
      color: theme.scaffoldBackgroundColor,
      child: RefreshIndicator(
        onRefresh: _loadTickets,
        child: ListView(
        physics: const AlwaysScrollableScrollPhysics(parent: BouncingScrollPhysics()),
        padding: EdgeInsets.fromLTRB(16, 14, 16, 116 + MediaQuery.paddingOf(context).bottom),
        children: [
          Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('HELP CENTRE', style: TextStyle(color: muted, fontSize: 10, fontWeight: FontWeight.w900, letterSpacing: 1.45)),
              const SizedBox(height: 5),
              Text('Support tickets', style: TextStyle(color: scheme.onSurface, fontSize: 27, height: 1.1, fontWeight: FontWeight.w900, letterSpacing: -.65)),
              const SizedBox(height: 5),
              Text('Track your requests and get help from our team.', style: TextStyle(color: muted, fontSize: 12, height: 1.45)),
            ])),
            const SizedBox(width: 10),
            Container(
              width: 44, height: 44,
              decoration: BoxDecoration(color: scheme.primary.withValues(alpha: .10), borderRadius: BorderRadius.circular(15), border: Border.all(color: scheme.primary.withValues(alpha: .16))),
              child: Icon(LucideIcons.headset, color: scheme.primary, size: 21),
            ),
          ]),
          const SizedBox(height: 19),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: dark ? const [Color(0xFF183B5E), Color(0xFF102943)] : const [Color(0xFF194B78), Color(0xFF123354)],
                begin: Alignment.topLeft, end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFF6D91B3).withValues(alpha: .28)),
              boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .16 : .07), blurRadius: 16, offset: const Offset(0, 6))],
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 36, height: 36, decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(11)), child: const Icon(LucideIcons.messageSquareText, color: gold, size: 18)),
                const SizedBox(width: 10),
                const Expanded(child: Text('How can we help?', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900))),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(color: Colors.white.withValues(alpha: .10), borderRadius: BorderRadius.circular(20)),
                  child: const Text('SUPPORT', style: TextStyle(color: Colors.white70, fontSize: 8, fontWeight: FontWeight.w900, letterSpacing: .8)),
                ),
              ]),
              const SizedBox(height: 9),
              const Text('Create a request for account, trading, payments or technical assistance.', style: TextStyle(color: Colors.white70, fontSize: 10.5, height: 1.5)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity, height: 45,
                child: FilledButton.icon(
                  onPressed: _openRequestForm,
                  icon: const Icon(LucideIcons.plus, size: 17),
                  label: const Text('Create a ticket', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900)),
                  style: FilledButton.styleFrom(backgroundColor: gold, foregroundColor: const Color(0xFF17243A), elevation: 0, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13))),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 23),
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('YOUR REQUESTS', style: TextStyle(color: scheme.onSurface, fontSize: 13, fontWeight: FontWeight.w900, letterSpacing: .55)),
              const SizedBox(height: 3),
              Text('View and filter your support history', style: TextStyle(color: muted, fontSize: 10)),
            ])),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            for (final item in [
              ('Open', _tickets.where((t) => _ticketStatus(t) == 'open').length, const Color(0xFFE39A24)),
              ('Pending', _tickets.where((t) => _ticketStatus(t) == 'pending').length, const Color(0xFF3989D6)),
              ('Closed', _tickets.where((t) => _ticketStatus(t) == 'closed').length, const Color(0xFF249B72)),
            ])
              Expanded(child: Container(
                margin: const EdgeInsets.only(right: 7), padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 10),
                decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(13), border: Border.all(color: border)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('${item.$2}', style: TextStyle(color: item.$3, fontSize: 17, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(item.$1, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: muted, fontSize: 8, fontWeight: FontWeight.w700)),
                ]),
              )),
          ]),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(14), border: Border.all(color: border)),
            child: Row(children: [
              for (final filter in filters)
                Expanded(child: Semantics(
                  button: true, selected: _filter == filter, label: '$filter tickets',
                  child: InkWell(
                    onTap: () {
                      AppHaptics.selectionClick();
                      setState(() => _filter = filter);
                    },
                    borderRadius: BorderRadius.circular(10),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 170), height: 38,
                      decoration: BoxDecoration(
                        color: _filter == filter ? scheme.primary.withValues(alpha: .12) : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                        border: _filter == filter ? Border.all(color: scheme.primary.withValues(alpha: .20)) : null,
                      ),
                      alignment: Alignment.center,
                      child: Text(filter, style: TextStyle(color: _filter == filter ? scheme.primary : muted, fontSize: 10, fontWeight: FontWeight.w900)),
                    ),
                  ),
                )),
            ]),
          ),
          const SizedBox(height: 13),
          if (_loading && _tickets.isEmpty)
            AppSkeletonizer(
              enabled: true,
              child: Column(
                children: [
                  for (var index = 0; index < 3; index++)
                    Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(children: [Expanded(child: Text('TICKET #000000')), Text('OPEN')]),
                          SizedBox(height: 9),
                          Text('Support request subject'),
                          SizedBox(height: 9),
                          Text('General Support'),
                          SizedBox(height: 11),
                          Divider(height: 1),
                          SizedBox(height: 9),
                          Text('Updated 00/00/0000'),
                        ],
                      ),
                    ),
                ],
              ),
            )
          else if (_loadError != null)
            Center(child: Column(children: [Text('Could not load tickets: $_loadError'), TextButton(onPressed: _loadTickets, child: const Text('Retry'))]))
          else if (_visibleTickets.isEmpty)
            Container(padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(color: surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: border)),
              child: Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(LucideIcons.inbox, size: 28, color: muted),
                const SizedBox(height: 8),
                Text(_filter == 'All' ? 'No support tickets yet.' : 'No ${_filter.toLowerCase()} tickets.',
                  style: TextStyle(color: scheme.onSurface, fontSize: 13, fontWeight: FontWeight.w700)),
                const SizedBox(height: 5),
                Text(_filter == 'All' ? 'Create a ticket and our team will follow up here.' : 'Try another status filter or pull down to refresh.',
                  textAlign: TextAlign.center, style: TextStyle(color: muted, fontSize: 11)),
                if (_filter == 'All') ...[
                  const SizedBox(height: 10),
                  TextButton.icon(onPressed: _openRequestForm, icon: const Icon(LucideIcons.plus, size: 15), label: const Text('Create ticket')),
                ],
              ])))
          else ...[
            if (_loading) const Padding(padding: EdgeInsets.only(bottom: 10), child: LinearProgressIndicator(minHeight: 2)),
            for (final ticket in _visibleTickets) _ticketCard(ticket, theme),
          ],
          const SizedBox(height: 12),

        ],
        ),
      ),
    );
  }
}



class _LiveTicketRequestSheet extends StatefulWidget {
  const _LiveTicketRequestSheet();
  @override
  State<_LiveTicketRequestSheet> createState() => _LiveTicketRequestSheetState();
}

class _LiveTicketRequestSheetState extends State<_LiveTicketRequestSheet> {
  final _form = GlobalKey<FormState>();
  final _subject = TextEditingController();
  final _description = TextEditingController();
  String _department = 'Trading & MT5';
  PlatformFile? _file;
  bool _busy = false;
  bool _picking = false;
  static const _departments = <(String, IconData, Color)>[
    ('Trading & MT5', Icons.trending_up, Color(0xFFFFA400)),
    ('Deposit & Payout', Icons.credit_card_outlined, Color(0xFF00B98B)),
    ('Account & KYC', Icons.verified_user_outlined, Color(0xFFB43DFF)),
    ('Partnership / IB', Icons.people_alt_outlined, Color(0xFFFF9D00)),
    ('Technical Issue', Icons.build_outlined, Color(0xFF00BCD4)),
    ('Others', Icons.help_outline, Color(0xFFFF4565)),
  ];
  @override
  void dispose() { _subject.dispose(); _description.dispose(); super.dispose(); }
  Future<void> _pick() async {
    setState(() => _picking = true);
    try {
      final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['png','jpg','jpeg','webp','pdf']);
      if (result.isEmpty || !mounted) return;
      final file = result.first;
      final size = await file.length();
      if (size == null || size > 5 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attachment must be 5 MB or smaller.')));
      } else { setState(() => _file = file); }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _supportErrorMessage(error, 'Could not attach the selected file.'),
            ),
          ),
        );
      }
    } finally { if (mounted) setState(() => _picking = false); }
  }
  Future<void> _submit() async {
    if (_busy || !_form.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      List<int>? bytes;
      if (_file != null) {
        bytes = await _file!.readAsBytes();
        if (bytes.isEmpty) throw const AuthApiException('Could not read the selected attachment.');
      }
      await AuthApi.instance.createSupportTicket(
        subject: _subject.text.trim(), description: _description.text.trim(),
        department: _department, fileName: _file?.name, fileBytes: bytes,
      );
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _supportErrorMessage(
                error,
                'Ticket could not be submitted. Please try again.',
              ),
            ),
          ),
        );
      }
    } finally { if (mounted) setState(() => _busy = false); }
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    InputDecoration dec(String hint) => InputDecoration(
      hintText: hint, filled: true, fillColor: theme.scaffoldBackgroundColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 13),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide(color: theme.dividerColor)),
    );
    return PopScope(
      canPop: !_busy,
      child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Material(color: scheme.surface, borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(padding: const EdgeInsets.fromLTRB(18, 14, 10, 12), child: Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Create support ticket', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                Text('Our team will respond in this conversation.', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10)),
              ])),
              IconButton(onPressed: _busy ? null : () => Navigator.pop(context), icon: const Icon(Icons.close)),
            ])),
            Divider(height: 1, color: theme.dividerColor),
            Flexible(child: Form(key: _form, child: ListView(shrinkWrap: true, padding: const EdgeInsets.all(18), children: [
              Text('DEPARTMENT', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9, fontWeight: FontWeight.w900)),
              const SizedBox(height: 9),
              LayoutBuilder(builder: (context, constraints) {
                final columns = constraints.maxWidth < 450 ? 2 : 3;
                final width = (constraints.maxWidth - (columns - 1) * 8) / columns;
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final item in _departments)
                    SizedBox(width: width, height: 42, child: _TicketDepartmentChip(
                      label: item.$1, icon: item.$2, accent: item.$3,
                      selected: _department == item.$1,
                      onTap: _busy ? () {} : () => setState(() => _department = item.$1),
                    )),
                ]);
              }),
              const SizedBox(height: 16),
              TextFormField(controller: _subject, maxLength: 175, decoration: dec('Subject').copyWith(counterText: ''),
                validator: (v) => v == null || v.trim().isEmpty ? 'Enter a subject' : null),
              const SizedBox(height: 10),
              TextFormField(controller: _description, minLines: 4, maxLines: 7, maxLength: 5000,
                decoration: dec('Describe the issue. Include relevant account IDs or error messages. Never share passwords.'),
                validator: (v) => v == null || v.trim().isEmpty ? 'Describe your issue' : null),
              OutlinedButton.icon(onPressed: _busy || _picking ? null : _pick,
                icon: const Icon(LucideIcons.paperclip, size: 16),
                label: Text(_picking ? 'Selecting…' : (_file?.name ?? 'Attach screenshot or PDF · max 5 MB'), overflow: TextOverflow.ellipsis)),
              if (_file != null) TextButton(onPressed: _busy ? null : () => setState(() => _file = null), child: const Text('Remove attachment')),
            ]))),
            Divider(height: 1, color: theme.dividerColor),
            Padding(padding: const EdgeInsets.fromLTRB(18, 10, 18, 14), child: Row(children: [
              Expanded(child: OutlinedButton(onPressed: _busy ? null : () => Navigator.pop(context), child: const Text('Cancel'))),
              const SizedBox(width: 9),
              Expanded(child: FilledButton.icon(onPressed: _busy ? null : _submit,
                icon: _busy ? const SizedBox(width: 15,height: 15,child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(LucideIcons.send, size: 15),
                label: Text(_busy ? 'Submitting…' : 'Submit ticket'))),
            ])),
          ]),
        ),
      ),
      ),
    );
  }
}

class _LiveTicketDetailsPage extends StatefulWidget {
  const _LiveTicketDetailsPage({required this.ticket});
  final Map<String, dynamic> ticket;
  @override
  State<_LiveTicketDetailsPage> createState() => _LiveTicketDetailsPageState();
}

class _LiveTicketDetailsPageState extends State<_LiveTicketDetailsPage> {
  final _reply = TextEditingController();
  Map<String, dynamic>? _ticket;
  List<Map<String, dynamic>> _messages = [];
  PlatformFile? _file;
  bool _loading = true, _sending = false, _picking = false;
  String? _error;
  int get _id => int.tryParse((_ticket?['id'] ?? widget.ticket['id'] ?? '').toString()) ?? 0;
  String get _status => (_ticket?['status'] ?? widget.ticket['status'] ?? 'open').toString().toLowerCase();
  @override
  void initState() { super.initState(); _ticket = Map<String, dynamic>.from(widget.ticket); _load(); }
  @override
  void dispose() { _reply.dispose(); super.dispose(); }
  Future<void> _load() async {
    try {
      final data = await AuthApi.instance.getSupportTicket(_id);
      final rows = data['messages'];
      if (!mounted) return;
      setState(() {
        _ticket = data;
        _messages = rows is List ? rows.whereType<Map>().map((e) => e.cast<String, dynamic>()).toList() : [];
        _loading = false; _error = null;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = _supportErrorMessage(
            error,
            'Unable to load ticket details. Please try again.',
          );
        });
      }
    }
  }
  Future<void> _pick() async {
    setState(() => _picking = true);
    try {
      final result = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['png','jpg','jpeg','webp','pdf']);
      if (result.isEmpty || !mounted) return;
      final file = result.first;
      final size = await file.length();
      if (size == null || size > 5 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attachment must be 5 MB or smaller.')));
      } else { setState(() => _file = file); }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _supportErrorMessage(error, 'Could not attach the selected file.'),
            ),
          ),
        );
      }
    } finally { if (mounted) setState(() => _picking = false); }
  }
  Future<void> _send() async {
    final content = _reply.text.trim();
    if (_sending || (content.isEmpty && _file == null) || _status == 'closed') return;
    AppHaptics.lightImpact();
    setState(() => _sending = true);
    try {
      List<int>? bytes;
      if (_file != null) {
        bytes = await _file!.readAsBytes();
        if (bytes.isEmpty) throw const AuthApiException('Could not read the selected attachment.');
      }
      await AuthApi.instance.replySupportTicket(ticketId: _id, message: content, fileName: _file?.name, fileBytes: bytes);
      if (!mounted) return;
      _reply.clear(); _file = null; FocusScope.of(context).unfocus();
      await _load();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _supportErrorMessage(error, 'Reply could not be sent. Please try again.'),
            ),
          ),
        );
      }
    } finally { if (mounted) setState(() => _sending = false); }
  }
  String _date(dynamic value) {
    final d = DateTime.tryParse((value ?? '').toString())?.toLocal();
    if (d == null) return '—';
    return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openMessageAttachment(Map<String, dynamic> message) async {
    final raw = (message['file'] ?? message['file_url'] ?? message['attachment_url'] ?? '').toString().trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attachment link is not available.')));
      return;
    }
    try {
      final base = AuthApi.instance.baseUri;
      final uri = Uri.parse(raw);
      final resolved = uri.hasScheme ? uri : base.resolve(raw.startsWith('/') ? raw : '/$raw');
      if (resolved.scheme != 'https' || resolved.host != AuthApi.instance.activeHost) {
        throw const FormatException('Untrusted attachment URL');
      }
      final opened = await launchUrl(resolved, mode: LaunchMode.externalApplication);
      if (!opened && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open attachment.')));
      }
    } catch (_) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Attachment link is invalid or unavailable.')));
    }
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final ticket = _ticket ?? widget.ticket;
    final raw = (ticket['subject'] ?? 'Support request').toString();
    final subject = raw.replaceFirst(RegExp(r'^\[[^\]]+\]\s*'), '');
    final dept = RegExp(r'^\[([^\]]+)\]').firstMatch(raw)?.group(1) ?? 'General Support';
    final statusColor = _status == 'closed' ? const Color(0xFF249B72) : _status == 'pending' ? const Color(0xFF3989D6) : const Color(0xFFE39A24);
    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(title: const Text('Ticket details', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        backgroundColor: theme.scaffoldBackgroundColor, surfaceTintColor: Colors.transparent,
        actions: [IconButton(
          tooltip: 'Refresh ticket conversation',
          onPressed: () { AppHaptics.selectionClick(); _load(); },
          icon: const Icon(LucideIcons.refreshCw, size: 18),
        )]),
      body: Column(children: [
        Expanded(child: _loading ? AppSkeletonizer(
          enabled: true,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('TICKET #000000'),
                  SizedBox(height: 9),
                  Text('Support request subject'),
                  SizedBox(height: 6),
                  Text('General Support · OPEN'),
                ]),
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Message from support'),
                  SizedBox(height: 10),
                  Text('Your request is being reviewed. We will follow up soon.'),
                ]),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: Container(
                  width: 220,
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                  child: const Text('Thank you for your update.'),
                ),
              ),
            ],
          ),
        )
          : _error != null ? Center(child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11)),
              TextButton(onPressed: _load, child: const Text('Retry')),
            ]))
          : ListView(padding: const EdgeInsets.all(16), children: [
              Container(padding: const EdgeInsets.all(15), decoration: BoxDecoration(color: scheme.surface, borderRadius: BorderRadius.circular(16), border: Border.all(color: theme.dividerColor)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Expanded(child: Text('TICKET #$_id', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9, fontWeight: FontWeight.w900))),
                    Text(_status.toUpperCase(), style: TextStyle(color: statusColor, fontSize: 9, fontWeight: FontWeight.w900)),
                  ]),
                  const SizedBox(height: 10),
                  Text(subject, style: TextStyle(color: scheme.onSurface, fontSize: 16, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 7),
                  Text(dept, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10)),
                  if ((ticket['description'] ?? '').toString().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(ticket['description'].toString(), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13, height: 1.5)),
                  ],
                  const SizedBox(height: 8),
                  Text('Created ${_date(ticket['created_at'])} · Updated ${_date(ticket['updated_at'])}', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9)),
                ])),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(child: Text('CONVERSATION', style: TextStyle(color: scheme.onSurface, fontSize: 12, fontWeight: FontWeight.w900))),
                Text('${_messages.length} messages', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 9)),
              ]),
              const SizedBox(height: 12),
              if (_messages.isEmpty) Padding(padding: const EdgeInsets.all(18), child: Text('No replies yet. Our team will respond here.', textAlign: TextAlign.center, style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10))),
              for (final message in _messages) _bubble(message, theme),
            ])),
        if (!_loading && _error == null)
          SafeArea(top: false, child: Container(
            padding: EdgeInsets.fromLTRB(12, 8, 12, 8 + MediaQuery.viewInsetsOf(context).bottom),
            decoration: BoxDecoration(color: scheme.surface, border: Border(top: BorderSide(color: theme.dividerColor))),
            child: _status == 'closed'
              ? Row(children: [
                  Expanded(child: Text('This ticket is closed.', style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10))),
                  TextButton(onPressed: _sending ? null : () async {
                    setState(() => _sending = true);
                    try {
                      await AuthApi.instance.changeSupportTicketStatus(_id, 'open');
                      await _load();
                    } catch (error) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              _supportErrorMessage(
                                error,
                                'Could not reopen ticket. Please try again.',
                              ),
                            ),
                          ),
                        );
                      }
                    } finally { if (mounted) setState(() => _sending = false); }
                  }, child: const Text('Reopen')),
                ])
              : Column(mainAxisSize: MainAxisSize.min, children: [
                  if (_file != null) Row(children: [
                    Expanded(child: Text(_file!.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: scheme.primary, fontSize: 9))),
                    IconButton(
                      tooltip: _sending ? 'Sending reply' : 'Remove attachment ${_file!.name}',
                      onPressed: _sending ? null : () => setState(() => _file = null),
                      icon: const Icon(Icons.close, size: 16),
                    ),
                  ]),
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    IconButton(
                      tooltip: _picking ? 'Selecting attachment' : _sending ? 'Sending reply' : 'Attach a file',
                      onPressed: _picking || _sending ? null : _pick,
                      icon: _picking
                          ? const SizedBox(width: 17, height: 17, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(LucideIcons.paperclip),
                    ),
                    Expanded(child: TextField(controller: _reply, minLines: 1, maxLines: 4,
                      decoration: InputDecoration(hintText: 'Write a reply…', filled: true, fillColor: theme.scaffoldBackgroundColor,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 13, vertical: 12),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(13), borderSide: BorderSide.none)))),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: Tooltip(
                        message: _sending ? 'Sending reply' : 'Send reply',
                        child: Semantics(
                          button: true,
                          enabled: !_sending,
                          label: _sending ? 'Sending reply' : 'Send reply',
                          child: FilledButton(
                            onPressed: _sending ? null : _send,
                            style: FilledButton.styleFrom(
                              padding: EdgeInsets.zero,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: _sending
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(LucideIcons.send, size: 16),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ]),
          )),
      ]),
    );
  }
  Widget _bubble(Map<String, dynamic> message, ThemeData theme) {
    final scheme = theme.colorScheme;
    final mine = message['sender']?.toString() == (_ticket?['created_by'] ?? widget.ticket['created_by'])?.toString();
    final content = (message['content'] ?? '').toString();
    final fileName = (message['file_name'] ?? '').toString();
    return Align(alignment: mine ? Alignment.centerRight : Alignment.centerLeft,
      child: ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * .86),
        child: Container(margin: const EdgeInsets.only(bottom: 10), padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: mine ? scheme.primary.withValues(alpha: .10) : scheme.surface,
            borderRadius: BorderRadius.circular(14), border: Border.all(color: theme.dividerColor.withValues(alpha: .7))),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(mine ? 'You' : (message['sender_name'] ?? 'Support team').toString(),
              style: TextStyle(color: mine ? scheme.primary : scheme.onSurface, fontSize: 9, fontWeight: FontWeight.w900)),
            if (content.isNotEmpty) ...[const SizedBox(height: 6), Text(content, style: TextStyle(color: scheme.onSurface, fontSize: 11, height: 1.45))],
            if (fileName.isNotEmpty || (message['file'] ?? message['file_url'] ?? message['attachment_url']) != null) ...[
              const SizedBox(height: 8),
              Material(
                color: scheme.primary.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  onTap: ((message['file'] ?? message['file_url'] ?? message['attachment_url'])?.toString().trim().isNotEmpty ?? false)
                      ? () => _openMessageAttachment(message)
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(LucideIcons.paperclip, size: 15, color: scheme.primary),
                      const SizedBox(width: 7),
                      Flexible(child: Text(fileName.isNotEmpty ? fileName : 'Open attachment',
                        maxLines: 2, overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.primary, fontSize: 12, fontWeight: FontWeight.w700))),
                      const SizedBox(width: 6),
                      Icon(LucideIcons.externalLink, size: 13, color: scheme.primary),
                    ]),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 5),
            Text(_date(message['created_at']), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 10)),
          ]),
        ),
      ),
    );
  }
}

class _TicketPressFeedback extends StatefulWidget {
  const _TicketPressFeedback({required this.child});

  final Widget child;

  @override
  State<_TicketPressFeedback> createState() => _TicketPressFeedbackState();
}

class _TicketPressFeedbackState extends State<_TicketPressFeedback> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (_pressed == value || !mounted) return;
    setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) => _setPressed(true),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed ? .985 : 1,
        duration: const Duration(milliseconds: 105),
        curve: Curves.easeOutCubic,
        child: AnimatedOpacity(
          opacity: _pressed ? .94 : 1,
          duration: const Duration(milliseconds: 105),
          child: widget.child,
        ),
      ),
    );
  }
}

class _TicketDepartmentChip extends StatelessWidget {
  const _TicketDepartmentChip({required this.label, required this.icon, required this.accent, required this.selected, required this.onTap});

  final String label;
  final IconData icon;
  final Color accent;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? accent.withValues(alpha: .12) : theme.colorScheme.surfaceContainerHighest.withValues(alpha: .28),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: selected ? accent : theme.dividerColor, width: selected ? 1.3 : 1),
          ),
          child: Row(
            children: [
              Icon(icon, color: accent, size: 16),
              const SizedBox(width: 7),
              Expanded(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: theme.colorScheme.onSurface, fontSize: 11, fontWeight: FontWeight.w700))),
            ],
          ),
        ),
      ),
    );
  }
}
