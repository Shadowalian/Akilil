import 'package:core/core.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:friend_professional/l10n/tr.dart';
import 'package:image_picker/image_picker.dart';

import '../auth/auth_controller.dart';

/// Letters needed before the experience and "about you" texts say something.
const _minText = 40;

/// The papers that prove each practice (same list as the server).
List<String> _proofTypes(String? pillar) => pillar == 'psychiatry'
    ? const ['professional_license', 'degree']
    : const ['professional_license', 'degree', 'certification', 'other'];

String _paperName(String type) => switch (type) {
      'government_id' => trx('Government ID', 'የመንግሥት መታወቂያ'),
      'professional_license' => trx('Licence', 'የሙያ ፈቃድ'),
      'degree' => trx('Degree', 'ዲግሪ'),
      'certification' => trx('Certificate', 'የምስክር ወረቀት'),
      _ => trx('Other proof', 'ሌላ ማስረጃ'),
    };

/// The application of a new professional. Until an admin approves it, this is
/// the only page they have: fill it in, wait, or correct it and send it again.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> with WidgetsBindingObserver {
  final _form = GlobalKey<FormState>();
  final _years = TextEditingController();
  final _experience = TextEditingController();
  final _about = TextEditingController();
  final _phone = TextEditingController();
  String? _pillar;
  String _proofType = 'professional_license';
  Map<String, dynamic> _application = const {};
  List<Map<String, dynamic>> _papers = const [];
  bool _loading = true;
  bool _filled = false;
  bool _sending = false;
  bool _tried = false;
  String? _uploading;
  String? _error;

  Dio get _dio => ref.read(dioProvider);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final c in [_years, _experience, _about, _phone]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // The answer may have come while they were away.
    if (state == AppLifecycleState.resumed && _application['status'] == 'in_review') _check();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _dio.get<Map<String, dynamic>>('/professionals/onboarding/status');
      if (mounted) setState(() => _show(res.data ?? const {}));
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, tr('Something went wrong. Please try again.')));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _show(Map<String, dynamic> data) {
    _application = Map<String, dynamic>.from(data['application'] as Map? ?? const {});
    _papers = [for (final d in (data['documents'] as List? ?? const []).whereType<Map>()) Map<String, dynamic>.from(d)];
    if (_filled) return; // never overwrite what they are typing
    _filled = true;
    final profile = data['profile'] as Map? ?? const {};
    final years = (profile['experience_years'] as num?)?.toInt() ?? 0;
    _pillar = (profile['category'] as Map?)?['slug'] as String?;
    _years.text = years > 0 ? '$years' : '';
    _experience.text = '${_application['experience_summary'] ?? ''}';
    _about.text = '${_application['bio'] ?? ''}';
    _phone.text = '${_application['phone'] ?? ''}';
  }

  /// Asks the server for the decision; the router opens the app once approved.
  Future<void> _check() async {
    try {
      await ref.read(authControllerProvider).refreshUser();
    } on DioException catch (_) {}
    if (mounted) await _load();
  }

  bool _usable(Map<String, dynamic> d) => !const {'rejected', 'reupload_required'}.contains(d['review_status']);
  List<Map<String, dynamic>> get _ids => _papers.where((d) => d['document_type'] == 'government_id').toList();
  List<Map<String, dynamic>> get _proofs => _papers.where((d) => d['document_type'] != 'government_id').toList();
  bool get _hasId => _ids.any(_usable);
  bool get _hasProof => _proofs.any((d) => _usable(d) && _proofTypes(_pillar).contains(d['document_type']));

  Future<void> _upload(String type) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_camera_rounded),
            title: Text(trx('Take a photo', 'ፎቶ ያንሱ')),
            onTap: () => Navigator.pop(c, ImageSource.camera),
          ),
          ListTile(
            leading: const Icon(Icons.photo_library_rounded),
            title: Text(trx('Choose a photo', 'ፎቶ ይምረጡ')),
            onTap: () => Navigator.pop(c, ImageSource.gallery),
          ),
          const SizedBox(height: 12),
        ]),
      ),
    );
    if (source == null) return;
    setState(() {
      _uploading = type;
      _error = null;
    });
    try {
      await _keepDraft(); // Android may close the app while the camera is open
      final photo = await ImagePicker().pickImage(source: source, maxWidth: 2400, maxHeight: 2400, imageQuality: 85);
      if (photo == null) return;
      final res = await _dio.post<Map<String, dynamic>>(
        '/professionals/onboarding/documents',
        data: FormData.fromMap({
          'document_type': type,
          'file': MultipartFile.fromBytes(await photo.readAsBytes(), filename: photo.name),
        }),
      );
      if (mounted) setState(() => _papers = [..._papers, res.data!]);
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, tr('Upload failed.')));
    } catch (_) {
      if (mounted) {
        setState(() => _error = trx(
              "Couldn't open that photo. Check that Akilil Pro may use your camera and photos.",
              'ፎቶውን መክፈት አልተቻለም። አኪሊል ፕሮ ካሜራዎንና ፎቶዎችዎን እንዲጠቀም መፍቀድዎን ያረጋግጡ።',
            ));
      }
    } finally {
      if (mounted) setState(() => _uploading = null);
    }
  }

  Future<void> _keepDraft() async {
    try {
      await _dio.put<void>('/me/professional-profile', data: {
        if (_about.text.trim().isNotEmpty) 'bio': _about.text.trim(),
        if (_experience.text.trim().isNotEmpty) 'experience_summary': _experience.text.trim(),
        'experience_years': ?int.tryParse(_years.text.trim()),
        'category_id': ?_pillar,
      });
    } on DioException catch (_) {
      // Sending the application saves everything again.
    }
  }

  Future<void> _remove(Map<String, dynamic> paper) async {
    try {
      await _dio.delete<void>('/professionals/onboarding/documents/${paper['id']}');
      if (mounted) setState(() => _papers = _papers.where((d) => d['id'] != paper['id']).toList());
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, tr('Something went wrong. Please try again.')));
    }
  }

  Future<void> _send() async {
    setState(() {
      _tried = true;
      _error = null;
    });
    final textOk = _form.currentState!.validate();
    if (!textOk || _pillar == null || !_hasId || !_hasProof) {
      setState(() => _error = trx('Some parts are still missing. They are marked in red.', 'ያልተሟሉ ክፍሎች አሉ። በቀይ ምልክት ተደርጎባቸዋል።'));
      return;
    }
    setState(() => _sending = true);
    try {
      final res = await _dio.post<Map<String, dynamic>>('/professionals/onboarding/submit', data: {
        'category': _pillar,
        'experience_years': int.parse(_years.text.trim()),
        'experience_summary': _experience.text.trim(),
        'bio': _about.text.trim(),
        'phone': _phone.text.trim(),
      });
      if (mounted) setState(() => _show(res.data ?? const {}));
    } on DioException catch (e) {
      if (mounted) setState(() => _error = apiErrorMessage(e.response?.data, tr('Something went wrong. Please try again.')));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        automaticallyImplyLeading: false,
        title: Text(trx('Your application', 'ማመልከቻዎ')),
        actions: [
          TextButton(
            onPressed: () => ref.read(authControllerProvider).logout(),
            child: Text(tr('Log out')),
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          const FriendAtmosphere(),
          SafeArea(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 560),
                child: _application.isEmpty
                    ? _starting()
                    : _application['can_edit'] == true
                        ? _fillIn()
                        : _waiting(),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _starting() => Center(
        child: _loading
            ? const CircularProgressIndicator()
            : Column(mainAxisSize: MainAxisSize.min, children: [
                Padding(padding: const EdgeInsets.all(20), child: Text(_error ?? '', textAlign: TextAlign.center)),
                FilledButton(onPressed: _load, child: Text(tr('Try again'))),
              ]),
      );

  Widget _waiting() => RefreshIndicator(
        onRefresh: _check,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(20),
          children: [
            BuddySays(
              size: 112,
              mood: BuddyMood.cheer,
              title: trx('Application sent', 'ማመልከቻዎ ተልኳል'),
              text: trx(
                'Our team is reading it and checking your papers. We will email you as soon as we decide.',
                'ቡድናችን ማመልከቻዎን እያነበበና ሰነዶችዎን እያረጋገጠ ነው። እንደወሰንን በኢሜይል እናሳውቅዎታለን።',
              ),
            ),
            const SizedBox(height: 24),
            CandyCard(
              child: Text(trx(
                'Until then clients cannot see or book you. Once you are approved, you set your price and your hours here.',
                'እስከዚያ ድረስ ደንበኞች ሊያዩዎትም ሆነ ሊይዙዎት አይችሉም። ሲፈቀድልዎ ዋጋዎንና ሰዓትዎን እዚሁ ያስተካክላሉ።',
              )),
            ),
            const SizedBox(height: 24),
            FriendGlowButton(
              label: trx('Check for an answer', 'ውሳኔ መኖሩን ይመልከቱ'),
              busy: _loading,
              expanded: true,
              onPressed: _check,
            ),
          ],
        ),
      );

  Widget _fillIn() {
    final reason = _application['review_note'] as String?;
    final declined = _application['status'] == 'rejected';
    String? long(String? v) => (v ?? '').trim().length < _minText
        ? trx('Write at least $_minText letters.', 'ቢያንስ $_minText ፊደላት ይጻፉ።')
        : null;

    return Form(
      key: _form,
      autovalidateMode: _tried ? AutovalidateMode.always : AutovalidateMode.disabled,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          BuddySays(
            size: 96,
            mood: declined ? BuddyMood.worried : BuddyMood.wave,
            title: declined ? trx('Not approved yet', 'ገና አልተፈቀደም') : trx('Tell us about your work', 'ስለ ሥራዎ ይንገሩን'),
            text: declined
                ? trx('Correct what our team asked for and send it again.', 'ቡድናችን የጠየቀውን አስተካክለው እንደገና ይላኩ።')
                : trx('Our team reads every application before clients can book.', 'ደንበኞች ከመያዛቸው በፊት ቡድናችን እያንዳንዱን ማመልከቻ ያነባል።'),
          ),
          if (declined && reason != null && reason.isNotEmpty) ...[
            const SizedBox(height: 16),
            CandyCard(
              tint: FriendColors.error,
              child: Text(trx('Reason: $reason', 'ምክንያት፦ $reason')),
            ),
          ],
          const SizedBox(height: 28),
          FriendSectionLabel(tr('What do you practise?')),
          FriendPillarPicker(
            selectedSlug: _pillar,
            compact: true,
            onSelected: (slug) => setState(() {
              _pillar = slug;
              if (!_proofTypes(slug).contains(_proofType)) _proofType = 'professional_license';
            }),
          ),
          if (_tried && _pillar == null) _missing(tr('Choose what you practise.')),
          const SizedBox(height: 28),
          FriendSectionLabel(trx('Your experience', 'የሥራ ልምድዎ')),
          TextFormField(
            key: const ValueKey('years'),
            controller: _years,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: trx('Years of experience', 'የልምድ ዓመታት')),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim()) ?? 0;
              return n < 1 || n > 70 ? trx('Enter the number of years, 1 or more.', 'የዓመታት ብዛት ያስገቡ፣ 1 ወይም ከዚያ በላይ።') : null;
            },
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('experience'),
            controller: _experience,
            minLines: 4,
            maxLines: 10,
            maxLength: 3000,
            decoration: InputDecoration(
              labelText: trx('Where you worked and studied', 'የሠሩበትና የተማሩበት'),
              helperText: trx('Only our team sees this.', 'ይህን የሚያየው ቡድናችን ብቻ ነው።'),
              alignLabelWithHint: true,
            ),
            validator: long,
          ),
          const SizedBox(height: 20),
          FriendSectionLabel(tr('About you')),
          TextFormField(
            key: const ValueKey('about'),
            controller: _about,
            minLines: 3,
            maxLines: 8,
            maxLength: 2000,
            decoration: InputDecoration(
              labelText: trx('How you help people', 'ሰዎችን እንዴት እንደሚረዱ'),
              helperText: trx('Clients read this on your profile.', 'ደንበኞች ይህን በገጽዎ ላይ ያነባሉ።'),
              alignLabelWithHint: true,
            ),
            validator: long,
          ),
          const SizedBox(height: 12),
          TextFormField(
            key: const ValueKey('phone'),
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              labelText: trx('Phone number', 'ስልክ ቁጥር'),
              helperText: trx('So our team can call you.', 'ቡድናችን እንዲደውልልዎ።'),
            ),
            validator: (v) => RegExp(r'^\+?[0-9][0-9 ()\-]{7,}$').hasMatch((v ?? '').trim())
                ? null
                : trx('Enter your phone number.', 'ስልክ ቁጥርዎን ያስገቡ።'),
          ),
          const SizedBox(height: 28),
          FriendSectionLabel(trx('Your papers', 'ሰነዶችዎ')),
          _paperCard(
            title: _paperName('government_id'),
            hint: trx('A clear photo of your ID or passport.', 'የመታወቂያዎ ወይም የፓስፖርትዎ ግልጽ ፎቶ።'),
            type: 'government_id',
            papers: _ids,
            done: _hasId,
          ),
          const SizedBox(height: 12),
          _paperCard(
            title: trx('Proof of your profession', 'የሙያ ማስረጃ'),
            hint: _pillar == 'psychiatry'
                ? trx('Your licence or your degree.', 'የሙያ ፈቃድዎ ወይም ዲግሪዎ።')
                : trx('A licence, degree, certificate, or a letter from your church or workplace.',
                    'ፈቃድ፣ ዲግሪ፣ የምስክር ወረቀት፣ ወይም ከቤተ ክርስቲያንዎ ወይም ከሥራ ቦታዎ የተጻፈ ደብዳቤ።'),
            type: _proofType,
            papers: _proofs,
            done: _hasProof,
            choices: _proofTypes(_pillar),
          ),
          const SizedBox(height: 24),
          if (_error != null) _missing(_error!),
          const SizedBox(height: 12),
          FriendGlowButton(
            label: declined ? trx('Send again', 'እንደገና ላክ') : trx('Send application', 'ማመልከቻ ላክ'),
            busy: _sending,
            expanded: true,
            onPressed: _uploading == null ? _send : null,
          ),
        ]),
      ),
    );
  }

  Widget _missing(String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: TextStyle(color: Theme.of(context).colorScheme.error)),
      );

  Widget _paperCard({
    required String title,
    required String hint,
    required String type,
    required List<Map<String, dynamic>> papers,
    required bool done,
    List<String> choices = const [],
  }) {
    final theme = Theme.of(context);
    return CandyCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(child: Text(title, style: theme.textTheme.titleMedium)),
          if (done) const Icon(Icons.check_circle_rounded, color: FriendColors.primary),
        ]),
        const SizedBox(height: 4),
        Text(hint, style: theme.textTheme.bodySmall),
        for (final d in papers)
          Row(children: [
            Expanded(
              child: Text(
                '${_paperName('${d['document_type']}')}: ${d['original_filename'] ?? ''}'
                '${_usable(d) ? '' : trx(' (send a new one)', ' (አዲስ ይላኩ)')}',
                overflow: TextOverflow.ellipsis,
                style: _usable(d) ? null : TextStyle(color: theme.colorScheme.error),
              ),
            ),
            if (d['review_status'] == 'pending')
              IconButton(
                tooltip: tr('Remove'),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => _remove(d),
              ),
          ]),
        if (choices.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            for (final c in choices)
              ChoiceChip(
                label: Text(_paperName(c)),
                selected: _proofType == c,
                onSelected: (_) => setState(() => _proofType = c),
              ),
          ]),
        ],
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: _uploading == null ? () => _upload(type) : null,
          icon: _uploading == type
              ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.add_a_photo_rounded),
          label: Text(papers.isEmpty ? trx('Add a photo', 'ፎቶ ያክሉ') : trx('Add another photo', 'ሌላ ፎቶ ያክሉ')),
        ),
        if (_tried && !done) _missing(trx('This is still missing.', 'ይህ ገና አልተሟላም።')),
      ]),
    );
  }
}
