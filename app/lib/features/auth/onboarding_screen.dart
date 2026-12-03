import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:app/theme/app_palette.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onFinished;

  const OnboardingScreen({super.key, required this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentPage = 0;

  final List<OnboardingSlide> _slides = [
    OnboardingSlide(
      title: 'Portal sync and marks alerts',
      description: 'Sync your grades, transcripts, and courses with offline caching and real-time alerts whenever new marks are posted.',
      icon: Icons.sync_rounded,
      iconColor: AppPalette.accentNow,
      bgColor: AppPalette.accentSoft,
    ),
    OnboardingSlide(
      title: 'Attendance & Safe Bunks',
      description: 'Monitor your attendance percentages in real-time. Know exactly how many classes you can miss safely without risking a fine.',
      icon: Icons.event_available_rounded,
      iconColor: AppPalette.success,
      bgColor: AppPalette.successSoft,
    ),
    OnboardingSlide(
      title: 'Timetable & Home Widget',
      description: 'Upload your campus schedule, pin the Next Class Android widget to your home screen, and find free classrooms on campus.',
      icon: Icons.calendar_month_rounded,
      iconColor: AppPalette.accentNow,
      bgColor: AppPalette.accentSoft,
    ),
    OnboardingSlide(
      title: 'Exam datesheet and GPA tools',
      description: 'Scan exam datesheets, calculate required marks for target grades, simulate your CGPA, and access past papers.',
      icon: Icons.calculate_rounded,
      iconColor: AppPalette.warning,
      bgColor: AppPalette.warningSoft,
    ),
  ];

  Future<void> _completeOnboarding() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('flex_onboarding_completed', true);
    widget.onFinished();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppPalette.dBg : AppPalette.lBg,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar with Skip button
            Align(
              alignment: Alignment.topRight,
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: _currentPage < _slides.length - 1
                    ? TextButton(
                        onPressed: _completeOnboarding,
                        child: Text(
                          'Skip',
                          style: TextStyle(
                            color: isDark ? AppPalette.dMuted : AppPalette.muted,
                            fontWeight: FontWeight.w600,
                            fontSize: 14,
                          ),
                        ),
                      )
                    : const SizedBox(height: 48),
              ),
            ),
            
            // Slider area
            Expanded(
              child: PageView.builder(
                controller: _pageController,
                itemCount: _slides.length,
                onPageChanged: (index) {
                  setState(() {
                    _currentPage = index;
                  });
                },
                itemBuilder: (context, index) {
                  final slide = _slides[index];
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32.0),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          width: 140,
                          height: 140,
                          decoration: BoxDecoration(
                            color: isDark ? slide.iconColor.withValues(alpha: 0.15) : slide.bgColor,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            slide.icon,
                            size: 64,
                            color: slide.iconColor,
                          ),
                        ),
                        const SizedBox(height: 40),
                        Text(
                          slide.title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? AppPalette.dText : AppPalette.ink,
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            letterSpacing: -0.5,
                          ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          slide.description,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: isDark ? AppPalette.dMuted : AppPalette.ink2,
                            fontSize: 14,
                            height: 1.6,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),

            // Bottom bar with indicators and action buttons
            Padding(
              padding: const EdgeInsets.fromLTRB(32.0, 16.0, 32.0, 32.0),
              child: Column(
                children: [
                  // Page Indicators
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_slides.length, (index) {
                      final isSelected = _currentPage == index;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: isSelected ? 24 : 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: isSelected
                              ? Theme.of(context).colorScheme.primary
                              : (isDark ? AppPalette.dBorder : AppPalette.borderStrong),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 40),
                  
                  // Action buttons
                  SizedBox(
                    width: double.infinity,
                    height: 56,
                    child: _currentPage == _slides.length - 1
                        ? ElevatedButton(
                            onPressed: _completeOnboarding,
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppPalette.accentNow,
                              foregroundColor: AppPalette.onAccentNow,
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: const Text(
                              'Get started',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          )
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const SizedBox(width: 48), // Spacer to balance next button
                              ElevatedButton(
                                onPressed: () {
                                  _pageController.nextPage(
                                    duration: const Duration(milliseconds: 300),
                                    curve: Curves.easeInOut,
                                  );
                                },
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppPalette.accentNow,
                                  foregroundColor: AppPalette.onAccentNow,
                                  elevation: 0,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: const [
                                    Text(
                                      'Next',
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(width: 8),
                                    Icon(Icons.arrow_forward_rounded, size: 16),
                                  ],
                                ),
                              ),
                            ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class OnboardingSlide {
  final String title;
  final String description;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;

  const OnboardingSlide({
    required this.title,
    required this.description,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
  });
}
