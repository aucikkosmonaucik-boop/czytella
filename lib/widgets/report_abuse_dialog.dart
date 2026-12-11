import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/czytella_provider.dart';
import '../services/api_service.dart';
import '../views/auth_dialog.dart';

class ReportAbuseDialog extends StatefulWidget {
  final String targetType;
  final String targetId;
  final String targetLabel;
  final String reportedUserId;
  final String reportedUserName;
  final String reportedUserEmail;

  const ReportAbuseDialog({
    super.key,
    required this.targetType,
    required this.targetId,
    required this.targetLabel,
    this.reportedUserId = '',
    this.reportedUserName = '',
    this.reportedUserEmail = '',
  });

  static Future<void> show(
    BuildContext context, {
    required String targetType,
    required String targetId,
    required String targetLabel,
    String reportedUserId = '',
    String reportedUserName = '',
    String reportedUserEmail = '',
  }) async {
    final provider = context.read<CzytellaProvider>();
    if (!provider.isAuthenticated || provider.currentUser == null) {
      final loggedIn = await AuthDialog.show(context);
      if (loggedIn != true || !context.mounted) return;
    }

    await showDialog<void>(
      context: context,
      builder: (_) => ReportAbuseDialog(
        targetType: targetType,
        targetId: targetId,
        targetLabel: targetLabel,
        reportedUserId: reportedUserId,
        reportedUserName: reportedUserName,
        reportedUserEmail: reportedUserEmail,
      ),
    );
  }

  @override
  State<ReportAbuseDialog> createState() => _ReportAbuseDialogState();
}

class _ReportAbuseDialogState extends State<ReportAbuseDialog> {
  static const List<Map<String, String>> _categories = [
    {'id': 'fraud', 'label': 'Podejrzenie oszustwa / wyłudzenia'},
    {'id': 'counterfeit', 'label': 'Fałszywa lub niezgodna książka'},
    {'id': 'spam', 'label': 'Spam lub niedozwolona reklama'},
    {'id': 'harassment', 'label': 'Nękanie lub obraźliwe treści'},
    {'id': 'other', 'label': 'Inna nieprawidłowość'},
  ];

  String _selectedCategory = 'fraud';
  final TextEditingController _descController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final user = context.read<CzytellaProvider>().currentUser;
    if (user == null) return;

    final desc = _descController.text.trim();
    if (desc.length < 5) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Opisz powód zgłoszenia (min. 5 znaków).'),
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    final ok = await ApiService.submitAbuseReport(
      targetType: widget.targetType,
      targetId: widget.targetId,
      targetLabel: widget.targetLabel,
      reportedUserId: widget.reportedUserId,
      reportedUserName: widget.reportedUserName,
      reportedUserEmail: widget.reportedUserEmail,
      reporterId: user.id,
      reporterName: user.name,
      reporterEmail: user.email,
      category: _selectedCategory,
      description: desc,
    );
    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (ok) {
      Navigator.of(context).pop();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Zgłoszenie zostało wysłane do administratora. Dziękujemy za pomoc!',
          ),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Nie udało się wysłać zgłoszenia. Spróbuj ponownie.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Dialog(
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 480),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.report_problem_outlined,
                    color: Color(0xFFE4002B),
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Zgłoś oszustwo lub nieprawidłowość',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                color: theme.colorScheme.surfaceContainerHighest.withOpacity(0.5),
                child: Text(
                  'Dotyczy: ${widget.targetLabel}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                value: _selectedCategory,
                decoration: const InputDecoration(
                  labelText: 'Kategoria zgłoszenia',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                  isDense: true,
                ),
                items: _categories
                    .map(
                      (c) => DropdownMenuItem(
                        value: c['id'],
                        child: Text(c['label']!),
                      ),
                    )
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedCategory = v);
                },
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _descController,
                minLines: 3,
                maxLines: 5,
                maxLength: 1000,
                decoration: const InputDecoration(
                  labelText: 'Szczegółowy opis',
                  hintText:
                      'Opisz dokładnie, co wzbudziło Twoje zastrzeżenia...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.zero),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  TextButton(
                    onPressed:
                        _isSubmitting ? null : () => Navigator.of(context).pop(),
                    child: const Text('Anuluj'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFE4002B),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    icon: _isSubmitting
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.send, size: 16),
                    label: const Text('Wyślij zgłoszenie'),
                    onPressed: _isSubmitting ? null : _submit,
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
