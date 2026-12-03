import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../services/api_service.dart';
import '../../widgets/custom_toast.dart';
import 'package:app/theme/tones.dart';

class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _rollNumberController = TextEditingController();
  final _emailController = TextEditingController();
  final _messageController = TextEditingController();
  
  String _selectedCategory = 'Suggestion';
  bool _isLoading = false;
  bool _isPreloading = true;


  final List<String> _categories = [
    'Suggestion',
    'Bug Report',
    'Feature Request',
    'Other'
  ];

  @override
  void initState() {
    super.initState();
    _loadPreloadedData();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _rollNumberController.dispose();
    _emailController.dispose();
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadPreloadedData() async {
    try {
      final preferences = await SharedPreferences.getInstance();
      
      // Load Roll Number
      String? rollNumber = preferences.getString('student_roll_number');
      if (rollNumber == null || rollNumber.isEmpty) {
        final storedCredentials = preferences.getString('uni_credentials');
        if (storedCredentials != null && storedCredentials.isNotEmpty) {
          try {
            final decoded = jsonDecode(storedCredentials);
            if (decoded is Map<String, dynamic>) {
              rollNumber = decoded['roll_number'];
            }
          } catch (_) {}
        }
      }

      // Load Name
      String? name;
      final storedDashboard = preferences.getString('flex_dashboard_data');
      if (storedDashboard != null && storedDashboard.isNotEmpty) {
        try {
          final decoded = jsonDecode(storedDashboard);
          if (decoded is Map<String, dynamic>) {
            name = decoded['name'];
          }
        } catch (_) {}
      }

      if (!mounted) return;
      setState(() {
        if (name != null) _nameController.text = name.trim();
        if (rollNumber != null) _rollNumberController.text = rollNumber.trim();
        _isPreloading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isPreloading = false;
      });
    }
  }

  Future<void> _submitFeedback() async {
    if (!(_formKey.currentState?.validate() ?? false)) {
      return;
    }

    setState(() {
      _isLoading = true;
    });

    final name = _nameController.text.trim();
    final rollNumber = _rollNumberController.text.trim().toUpperCase();
    final email = _emailController.text.trim();
    final message = _messageController.text.trim();

    final result = await ApiService.submitFeedback(
      name: name.isNotEmpty ? name : 'Anonymous',
      rollNumber: rollNumber.isNotEmpty ? rollNumber : 'N/A',
      email: email.isNotEmpty ? email : 'N/A',
      category: _selectedCategory,
      message: message,
    );

    if (!mounted) return;
    setState(() {
      _isLoading = false;
    });

    if (result['success']) {
      final emailSent = result['emailSent'] ?? true;
      _showSuccessDialog(emailSent, result['message']);
    } else {
      _showErrorSnackBar(result['message']);
    }
  }

  void _showSuccessDialog(bool emailSent, String serverMessage) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) {
        final t = Tones.of(context);
        return AlertDialog(
          icon: Icon(emailSent ? Icons.check_circle_outline_rounded : Icons.info_outline_rounded, size: 36, color: emailSent ? t.success : t.warning),
          title: Text(emailSent ? 'Thanks for the feedback' : 'Feedback saved', textAlign: TextAlign.center),
          content: Text(
            emailSent
                ? "It's on its way to the Flex Connect team. If you left an email, we'll reply there."
                : 'We saved your feedback, but the email to the team didn\'t send. $serverMessage',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: t.muted, height: 1.5),
          ),
          actions: [
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  Navigator.pop(context);
                },
                child: const Text('Done'),
              ),
            ),
          ],
        );
      },
    );
  }

  void _showErrorSnackBar(String errorMsg) {
    CustomToast.showError(context, errorMsg);
  }

  @override
  Widget build(BuildContext context) {
    final t = Tones.of(context);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 4,
        title: Text('Send feedback', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600, letterSpacing: -0.3, color: t.ink)),
      ),
      body: _isPreloading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
                children: [
                  Text(
                    'Found a bug or have an idea? Tell us. Every message is read.',
                    style: TextStyle(fontSize: 14, color: t.muted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  _sectionLabel(t, "What's it about?"),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [for (final cat in _categories) _categoryChip(t, cat)],
                  ),
                  const SizedBox(height: 24),
                  _sectionLabel(t, 'Your message'),
                  TextFormField(
                    controller: _messageController,
                    style: TextStyle(fontSize: 15, color: t.ink, height: 1.5),
                    maxLines: 7,
                    minLines: 5,
                    maxLength: 1000,
                    textCapitalization: TextCapitalization.sentences,
                    validator: (value) =>
                        (value == null || value.trim().isEmpty) ? 'Write a message before sending.' : null,
                    decoration: InputDecoration(
                      hintText: _messageHint,
                      counterStyle: TextStyle(color: t.faint, fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _sectionLabel(t, 'So we can reply (optional)'),
                  Column(
                      children: [
                        TextFormField(
                          controller: _nameController,
                          style: TextStyle(color: t.ink),
                          textCapitalization: TextCapitalization.words,
                          decoration: const InputDecoration(labelText: 'Name'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _rollNumberController,
                          style: TextStyle(color: t.ink),
                          textCapitalization: TextCapitalization.characters,
                          decoration: const InputDecoration(labelText: 'Roll number', hintText: '23L-0000'),
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: _emailController,
                          style: TextStyle(color: t.ink),
                          keyboardType: TextInputType.emailAddress,
                          autocorrect: false,
                          validator: (value) {
                            final v = value?.trim() ?? '';
                            if (v.isEmpty) return null;
                            return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v) ? null : 'Enter a valid email, like you@example.com.';
                          },
                          decoration: const InputDecoration(labelText: 'Email', hintText: 'you@example.com'),
                        ),
                      ],
                    ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _isLoading ? null : _submitFeedback,
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(vertical: 16)),
                    child: _isLoading
                        ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: t.onAccent, strokeWidth: 2))
                        : const Text('Send feedback'),
                  ),
                ],
              ),
            ),
    );
  }

  String get _messageHint => switch (_selectedCategory) {
        'Bug Report' => 'What happened, and what did you expect? Which screen were you on?',
        'Feature Request' => 'What would you like the app to do, and how would it help you?',
        _ => 'What can we make better?',
      };

  Widget _sectionLabel(Tones t, String text) {
    return Padding(
      padding: const EdgeInsets.only(left: 2, bottom: 10),
      child: Text(text, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: t.ink)),
    );
  }

  Widget _categoryChip(Tones t, String cat) {
    final selected = _selectedCategory == cat;
    final label = switch (cat) {
      'Bug Report' => 'Something broke',
      'Feature Request' => 'Feature idea',
      _ => cat,
    };
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: () => setState(() => _selectedCategory = cat),
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? t.accent : t.surface,
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: selected ? t.onAccent : t.muted)),
        ),
      ),
    );
  }
}
