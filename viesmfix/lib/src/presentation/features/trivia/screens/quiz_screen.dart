import 'package:flutter/material.dart';

class QuizScreen extends StatefulWidget {
  final String quizTitle;
  
  const QuizScreen({super.key, required this.quizTitle});

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> with SingleTickerProviderStateMixin {
  int _currentQuestionIndex = 0;
  bool _isListening = false;
  String _voiceInput = "";
  
  // Mock Questions covering multiple types
  final List<Map<String, dynamic>> _questions = [
    {
      'type': 'MULTIPLE_CHOICE',
      'text': 'What is the name of Harry\'s owl?',
      'options': ['Crookshanks', 'Hedwig', 'Buckbeak', 'Scabbers'],
      'correctIndex': 1,
    },
    {
      'type': 'VOICE',
      'text': 'Speak the name of the wizard prison:',
      'options': [], // Voice uses speech recognition
      'correctAnswer': 'Azkaban'
    },
    {
      'type': 'IMAGE_SCENE',
      'text': 'Which movie is this scene from?',
      'imageUrl': 'https://example.com/scene.jpg', // Placeholder
      'options': ['Sorcerer\'s Stone', 'Chamber of Secrets', 'Prisoner of Azkaban', 'Goblet of Fire'],
      'correctIndex': 2,
    }
  ];

  late AnimationController _progressController;

  @override
  void initState() {
    super.initState();
    _progressController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15), // 15 seconds per question
    )..addListener(() {
        setState(() {});
      });
    _progressController.forward();
  }

  @override
  void dispose() {
    _progressController.dispose();
    super.dispose();
  }

  void _submitAnswer(bool isCorrect) {
    _progressController.stop();
    
    // Show result feedback overlay
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              isCorrect ? Icons.check_circle : Icons.cancel, 
              color: isCorrect ? Colors.green : Colors.red,
              size: 80,
            ),
            const SizedBox(height: 16),
            Text(
              isCorrect ? '+50 XP!' : 'Incorrect!',
              style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
            )
          ],
        ),
      ),
    );

    Future.delayed(const Duration(seconds: 2), () {
      if (!mounted) return;
      Navigator.pop(context); // remove dialog
      if (_currentQuestionIndex < _questions.length - 1) {
        setState(() {
          _currentQuestionIndex++;
          _voiceInput = "";
        });
        _progressController.reset();
        _progressController.forward();
      } else {
        _showCompletionScreen();
      }
    });
  }

  void _showCompletionScreen() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(builder: (context) => const QuizResultsScreen()),
    );
  }

  void _toggleVoiceListening() {
    setState(() {
      _isListening = !_isListening;
      if (_isListening) {
        // Mocking speech recognition delay
        Future.delayed(const Duration(seconds: 2), () {
          setState(() {
            _voiceInput = "Azkaban";
            _isListening = false;
          });
          _submitAnswer(true); // Automatically submit if it matches
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final question = _questions[_currentQuestionIndex];
    final isImage = question['type'] == 'IMAGE_SCENE';
    final isVoice = question['type'] == 'VOICE';

    return Scaffold(
      backgroundColor: const Color(0xFF13131A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(widget.quizTitle),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Progress Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Question ${_currentQuestionIndex + 1}/${_questions.length}', 
                    style: const TextStyle(color: Colors.white54, fontWeight: FontWeight.bold)),
                  Text('${(15 - (_progressController.value * 15)).ceil()}s', 
                    style: TextStyle(color: _progressController.value > 0.8 ? Colors.red : Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                ],
              ),
              const SizedBox(height: 12),
              LinearProgressIndicator(
                value: 1.0 - _progressController.value,
                backgroundColor: Colors.white10,
                color: _progressController.value > 0.8 ? Colors.red : const Color(0xFFF43F5E),
                minHeight: 8,
                borderRadius: BorderRadius.circular(4),
              ),
              
              const SizedBox(height: 48),

              // Image Render (If Applicable)
              if (isImage)
                Container(
                  height: 200,
                  margin: const EdgeInsets.only(bottom: 24),
                  decoration: BoxDecoration(
                    color: Colors.white10,
                    borderRadius: BorderRadius.circular(16),
                    image: const DecorationImage(
                      image: NetworkImage('https://image.tmdb.org/t/p/w500/bvYjhsbxOBwpm8xLE5BhdA3a8CZ.jpg'), // Demo poster
                      fit: BoxFit.cover,
                    )
                  ),
                ),

              // Question Text
              Text(
                question['text'],
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold, height: 1.3),
                textAlign: TextAlign.center,
              ),
              
              const Spacer(),

              // Answer Input Type
              if (isVoice)
                Column(
                  children: [
                    Text(
                      _voiceInput.isEmpty ? "Tap microphone and speak..." : 'You said: "$_voiceInput"',
                      style: const TextStyle(color: Colors.white70, fontSize: 16),
                    ),
                    const SizedBox(height: 32),
                    GestureDetector(
                      onTap: _toggleVoiceListening,
                      child: Container(
                        width: 100, height: 100,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _isListening ? Colors.red.withValues(alpha: 0.2) : Colors.white10,
                          border: Border.all(color: _isListening ? Colors.red : Colors.white24, width: 2),
                        ),
                        child: Icon(Icons.mic, color: _isListening ? Colors.red : Colors.white, size: 48),
                      ),
                    ),
                  ],
                )
              else
                // Standard Multiple Choice Buttons
                ...List.generate(
                  (question['options'] as List).length,
                  (index) => Padding(
                    padding: const EdgeInsets.only(bottom: 16.0),
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white10,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 20),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        elevation: 0,
                      ),
                      onPressed: () => _submitAnswer(index == question['correctIndex']),
                      child: Text(
                        question['options'][index],
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                ),
                
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class QuizResultsScreen extends StatelessWidget {
  const QuizResultsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF13131A),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.emoji_events, color: Colors.yellow, size: 120),
            const SizedBox(height: 24),
            const Text('Quiz Completed!', style: TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            const Text('+150 XP Earned', style: TextStyle(color: Colors.greenAccent, fontSize: 20, fontWeight: FontWeight.bold)),
            const SizedBox(height: 48),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF43F5E),
                padding: const EdgeInsets.symmetric(horizontal: 48, vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
              ),
              onPressed: () => Navigator.pop(context),
              child: const Text('Return to Movie', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
            )
          ],
        ),
      ),
    );
  }
}
