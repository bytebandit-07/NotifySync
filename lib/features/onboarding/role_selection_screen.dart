import 'package:flutter/material.dart';
import 'package:gap/gap.dart';
import 'package:hive_flutter/hive_flutter.dart';
import '../sender/sender_dashboard.dart';

class RoleSelectionScreen extends StatelessWidget {
  const RoleSelectionScreen({super.key});

  Future<void> _selectRole(BuildContext context, String role) async {
    final box = Hive.box('app_settings');
    await box.put('role', role);
    
    if (!context.mounted) return;

    if (role == 'sender') {
      Navigator.pushReplacement(
        context, 
        MaterialPageRoute(builder: (context) => const SenderDashboard())
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Receiver Mode coming soon..."))
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Gap(40),
              const Text("Identity Check", style: TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: Colors.white)),
              const Text("Who are you in this network?", style: TextStyle(fontSize: 16, color: Colors.grey)),
              const Gap(40),
              
              _RoleCard(
                title: "SENDER",
                subtitle: "Non-PTA / Secondary Device",
                icon: Icons.send_rounded,
                color: const Color(0xFF2979FF),
                onTap: () => _selectRole(context, 'sender'),
              ),
              
              const Gap(20),
              
              _RoleCard(
                title: "RECEIVER",
                subtitle: "PTA Approved / Primary Device",
                icon: Icons.download_rounded,
                color: const Color(0xFFFFD600),
                isDarkText: true,
                onTap: () => _selectRole(context, 'receiver'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool isDarkText;

  const _RoleCard({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.onTap,
    this.isDarkText = false,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withOpacity(0.5), width: 1),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: color.withOpacity(0.2), shape: BoxShape.circle),
              child: Icon(icon, color: color, size: 32),
            ),
            const Gap(20),
            
            // 🦇 FIX: Expanded lagaya taake text overflow na ho
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: color, letterSpacing: 1),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.grey),
                    overflow: TextOverflow.ellipsis, // Text kat jaye ga agar had se barha
                    maxLines: 2,
                  ),
                ],
              ),
            ),

            Icon(Icons.chevron_right, color: Colors.white.withOpacity(0.5)),
          ],
        ),
      ),
    );
  }
}