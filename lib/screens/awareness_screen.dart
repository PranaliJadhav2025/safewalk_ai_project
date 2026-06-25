import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AwarenessScreen extends StatelessWidget {
  const AwarenessScreen({super.key});

  Future<void> _makePhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(scheme: 'tel', path: phoneNumber);
    try {
      if (await canLaunchUrl(launchUri)) {
        await launchUrl(launchUri);
      }
    } catch (e) {
      debugPrint("Error launching call: $e");
    }
  }

  Future<void> _launchVideo(String videoUrl) async {
    final Uri url = Uri.parse(videoUrl);
    try {
      // mode: LaunchMode.externalApplication मुळे थेट YouTube ॲप उघडते
      await launchUrl(url, mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('Could not launch $videoUrl: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FE),
      appBar: AppBar(
        title: const Text(
          "Safety Awareness",
          style: TextStyle(color: Color(0xFF3271A5), fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // १. Self-Defense Tips
            _buildAwarenessCard(
              context: context,
              title: "Self-Defense Tips",
              desc: "Smart survival techniques every woman should know",
              icon: Icons.shield,
              color: const Color(0xFFD81B60),
              bgColor: const Color(0xFFFFF0F5),
              videoUrl: "https://youtu.be/d2Kq83js5Eg?si=1xvmk229XhsX_CEI",
              slogan: "Your Safety is Your Power! 🛡️💪🔥",
              details:
              "⚡ QUICK ESCAPE TECHNIQUES:\n\n"
                  "• Palm Strike – Hit upward toward nose.\n"
                  "• Elbow Strike – Strong close-range attack.\n"
                  "• Knee Strike – Target groin & escape fast.\n"
                  "• Heel Stomp – Break attacker’s balance.\n"
                  "• Groin Kick – Quick disabling move.\n"
                  "• Eye Attack – Only in extreme danger.\n"
                  "• Throat Push – Sudden push to throat to create space.\n"
                  "• Push, Shout & Run – Attract attention immediately.\n\n"

                  "🛑 IF SOMEONE GRABS YOU:\n\n"
                  "• Twist wrist toward thumb gap.\n"
                  "• Drop body weight suddenly.\n"
                  "• Use elbow backward if grabbed from behind.\n"
                  "• Bend forward quickly to loosen grip.\n"
                  "• Scratch or hit sensitive areas to distract.\n"
                  "• Create space & RUN immediately.\n\n"

                  "🚨 EMERGENCY RESPONSE ACTIONS:\n\n"
                  "• Shout loudly: 'HELP!' or 'FIRE!' to attract attention.\n"
                  "• Call 112 (National Emergency Helpline - India).\n"
                  "• Use mobile emergency SOS feature.\n"
                  "• Move towards crowded or well-lit places.\n"
                  "• Inform trusted person immediately.\n\n"

                  "🚶 SMART SAFETY HABITS:\n\n"
                  "• Walk confidently & stay alert.\n"
                  "• Avoid phone distraction in public.\n"
                  "• Trust your instincts.\n"
                  "• Carry whistle or safety alarm.\n"
                  "• Avoid isolated shortcuts at night.\n"
                  "• Keep vehicle doors locked.\n\n"

                  "🎒 PREVENTION TIPS:\n\n"
                  "• Share live location.\n"
                  "• Keep emergency contacts ready.\n"
                  "• Avoid poorly lit areas.\n"
                  "• Take certified self-defense training.\n"
                  "• Install trusted safety apps.\n"
                  "• Inform family during late travel.\n"
                  "• Avoid sharing personal details with strangers.\n\n"

                  "💡 IMPORTANT REMINDER:\n"
                  "Confidence, awareness and quick thinking can save your life.\n"
                  "Stay alert. Stay strong. Stay fearless.\n\n"

                  "✨ Confidence + Awareness = Protection.",
            ),


            // २. Emergency Helplines
            _buildAwarenessCard(
              context: context,
              title: "Emergency Helplines",
              desc: "Important numbers & life-saving actions",
              icon: Icons.phone_in_talk,
              color: const Color(0xFFFF9800),
              bgColor: const Color(0xFFFFF8E1),
              videoUrl: "https://youtube.com/shorts/jsg0AXQu5rc?si=ed6-yG_FbH3TT2rQ",
              slogan: "Prepare Today, Stay Safe Tomorrow! 📞🚨✨",
              details:
              "🚨 NATIONAL EMERGENCY NUMBERS (INDIA):\n\n"
                  "📞 112 – All-in-one Emergency (Police / Fire / Ambulance)\n"
                  "📞 100 – Police\n"
                  "📞 1091 – Women Helpline\n"
                  "📞 181 – Women Distress Helpline\n"
                  "📞 108 – Ambulance\n"
                  "📞 1098 – Child Helpline\n"
                  "📞 1930 – Cyber Crime Helpline\n"
                  "📞 14567 – Senior Citizen Helpline\n"
                  "📞 102 – Medical Emergency\n"
                  "📞 101 – Fire Emergency\n\n"

                  "📍 WHEN TO CALL:\n\n"
                  "• Stalking or harassment.\n"
                  "• Domestic violence.\n"
                  "• Medical emergency.\n"
                  "• Road accident.\n"
                  "• Online fraud or blackmail.\n"
                  "• Suspicious activity nearby.\n"
                  "• Lost or missing person case.\n\n"

                  "📢 DURING THE CALL:\n\n"
                  "• Stay calm & speak clearly.\n"
                  "• Share your exact location (landmark if possible).\n"
                  "• Explain situation briefly but clearly.\n"
                  "• Mention if anyone is injured.\n"
                  "• Follow operator instructions carefully.\n"
                  "• Do not disconnect until told.\n\n"

                  "📲 MOBILE EMERGENCY FEATURES:\n\n"
                  "• Press power button 3–5 times for SOS (Android/iPhone).\n"
                  "• Enable Emergency Sharing in phone settings.\n"
                  "• Add emergency contacts in phone.\n"
                  "• Use trusted safety apps.\n\n"

                  "🔐 DIGITAL & ONLINE SAFETY:\n\n"
                  "• Never share OTP or bank details.\n"
                  "• Avoid unknown links.\n"
                  "• Report cyber abuse immediately.\n"
                  "• Keep social media accounts private.\n"
                  "• Block & report suspicious profiles.\n\n"

                  "👩‍👩‍👧 SAFETY PREPAREDNESS TIPS:\n\n"
                  "• Save helpline numbers on speed dial.\n"
                  "• Inform family during late travel.\n"
                  "• Share live location in risky situations.\n"
                  "• Keep emergency cash available.\n"
                  "• Trust your instincts.\n\n"

                  "✨ One call at the right time can save a life.",
            ),
            // ३. Know Your Rights
            _buildAwarenessCard(
              context: context,
              title: "Know Your Rights",
              desc: "Legal protection & empowerment for women in India",
              icon: Icons.gavel,
              color: const Color(0xFF8E24AA),
              bgColor: const Color(0xFFF3E5F5),
              videoUrl: "https://youtu.be/8kobGI5H1pY?si=Xwr7ol7UdIaSZ34K",
              slogan: "Knowledge of Law is Your Shield! ⚖️📖✨",
              details:
              "⚖️ POLICE RIGHTS:\n\n"
                  "• Zero FIR at any police station.\n"
                  "• No arrest after sunset (except special case).\n"
                  "• Right to female officer.\n"
                  "• Free copy of FIR.\n"
                  "• Right to record statement at home (if victim).\n"
                  "• Medical examination by female doctor.\n"
                  "• Police cannot refuse to register complaint.\n\n"

                  "🏢 WORKPLACE RIGHTS:\n\n"
                  "• Protection under POSH Act 2013.\n"
                  "• Equal pay for equal work.\n"
                  "• Safe working environment mandatory.\n"
                  "• 26 weeks maternity leave.\n"
                  "• Internal Complaints Committee (ICC) required in offices.\n"
                  "• Protection against workplace harassment.\n"
                  "• Right to complain without fear of retaliation.\n\n"

                  "🏠 DOMESTIC VIOLENCE RIGHTS:\n\n"
                  "• Protection under DV Act 2005.\n"
                  "• Right to residence & maintenance.\n"
                  "• Free legal support.\n"
                  "• Protection orders from court.\n"
                  "• Custody orders for children.\n"
                  "• Compensation for mental & physical abuse.\n\n"

                  "👧 CHILD RIGHTS:\n\n"
                  "• POCSO Act protection.\n"
                  "• Free & compulsory education (RTE Act).\n"
                  "• Protection from child marriage.\n"
                  "• Protection from child labour.\n"
                  "• Right to identity & dignity.\n\n"

                  "🌐 CYBER RIGHTS:\n\n"
                  "• Protection against online harassment.\n"
                  "• Right to report cyber bullying.\n"
                  "• Strict punishment for revenge porn.\n"
                  "• Protection under IT Act 2000.\n\n"

                  "📜 LEGAL SUPPORT & AWARENESS:\n\n"
                  "• Free legal aid available for women.\n"
                  "• Fast-track courts for sensitive cases.\n"
                  "• Right to privacy during investigation.\n"
                  "• Victim identity must be protected.\n\n"

                  "📚 Law exists to protect you. Stay aware, stay confident & stay empowered.",
            ),
            const SizedBox(height: 25),

            // ४. Quick Emergency Help (Main Screen List)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(25),
              decoration: BoxDecoration(
                color: const Color(0xFFFFF8E1),
                borderRadius: BorderRadius.circular(30),
                boxShadow: [
                  BoxShadow(color: Colors.black.withOpacity(0.05), blurRadius: 15, offset: const Offset(0, 5))
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    "Emergency Help",
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87),
                  ),
                  const SizedBox(height: 20),
                  _buildHelplineRow("Women Helpline", "1091", const Color(0xFFE57373)),
                  const Divider(height: 30),
                  _buildHelplineRow("Police Emergency", "100", const Color(0xFF81B1F4)),
                  const Divider(height: 30),
                  _buildHelplineRow("Ambulance", "108", const Color(0xFF81C784)),
                ],
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildAwarenessCard({
    required BuildContext context,
    required String title,
    required String desc,
    required IconData icon,
    required Color color,
    required Color bgColor,
    required String videoUrl,
    required String slogan,
    required String details,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(25),
      ),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(icon, color: color, size: 30),
                ),
                const SizedBox(width: 15),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: color),
                      ),
                      const SizedBox(height: 5),
                      Text(
                        desc,
                        style: TextStyle(fontSize: 14, color: color.withOpacity(0.7), height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: TextButton(
                    onPressed: () {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (context) => AwarenessDetailScreen(
                            title: title,
                            slogan: slogan,
                            details: details,
                            color: color,
                          ),
                        ),
                      );
                    },
                    child: Text(
                      "Read More >",
                      style: TextStyle(color: color.withOpacity(0.8), fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                Flexible(
                  flex: 2,
                  child: ElevatedButton.icon(
                    onPressed: () => _launchVideo(videoUrl),
                    icon: const Icon(Icons.play_circle_fill, size: 18, color: Colors.white),
                    label: const Text(
                      "Watch Video",
                      style: TextStyle(color: Colors.white, fontSize: 13),
                      overflow: TextOverflow.ellipsis,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: color,
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(30),
                      ),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHelplineRow(String label, String number, Color iconColor) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.black54)),
            const SizedBox(height: 5),
            Text(number, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: Colors.black87)),
          ],
        ),
        GestureDetector(
          onTap: () => _makePhoneCall(number),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: iconColor.withOpacity(0.15), shape: BoxShape.circle),
            child: Icon(Icons.phone, color: iconColor, size: 28),
          ),
        ),
      ],
    );
  }
}

class AwarenessDetailScreen extends StatelessWidget {
  final String title;
  final String slogan;
  final String details;
  final Color color;

  const AwarenessDetailScreen({
    super.key,
    required this.title,
    required this.slogan,
    required this.details,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: color,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(25),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              width: double.infinity,
              decoration: BoxDecoration(
                color: color.withOpacity(0.1),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: color.withOpacity(0.3)),
              ),
              child: Text(
                slogan,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: color,
                ),
              ),
            ),
            const SizedBox(height: 30),
            const Text(
              "Important Information & Action Plan:",
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Colors.black87),
            ),
            const SizedBox(height: 15),
            Text(
              details,
              style: const TextStyle(
                fontSize: 16,
                height: 1.7,
                color: Colors.black87,
              ),
            ),
            const SizedBox(height: 40),
            Center(
              child: ElevatedButton(
                onPressed: () => Navigator.pop(context),
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 15),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                ),
                child: const Text("Got it!", style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 30),
          ],
        ),
      ),
    );
  }
}