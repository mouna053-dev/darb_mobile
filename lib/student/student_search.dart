import 'package:flutter/material.dart';

class StudentSearchScreen extends StatefulWidget {
  const StudentSearchScreen({super.key});

  @override
  State<StudentSearchScreen> createState() => _StudentSearchScreenState();
}

class _StudentSearchScreenState extends State<StudentSearchScreen> {
  static const Color navy = Color(0xFF101D36);
  static const Color blue = Color(0xFF2878E8);
  static const Color orange = Color(0xFFFF9638);
  static const Color background = Color(0xFFF1F5FC);

  final departureController = TextEditingController();
  final destinationController = TextEditingController();

  bool hasSearched = false;

  @override
  void dispose() {
    departureController.dispose();
    destinationController.dispose();
    super.dispose();
  }

  void searchTrip() {
    FocusScope.of(context).unfocus();

    final departure = departureController.text.trim();
    final destination = destinationController.text.trim();

    if (departure.isEmpty || destination.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter departure and destination.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (departure.toLowerCase() == destination.toLowerCase()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Departure and destination must be different.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    setState(() {
      hasSearched = true;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Searching from $departure to $destination'),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void swapLocations() {
    final departure = departureController.text;
    final destination = destinationController.text;

    setState(() {
      departureController.text = destination;
      destinationController.text = departure;
      hasSearched = false;
    });
  }

  Widget locationField({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    required Color color,
    TextInputAction action = TextInputAction.next,
  }) {
    return TextField(
      controller: controller,
      textInputAction: action,
      onChanged: (_) {
        if (hasSearched) {
          setState(() => hasSearched = false);
        }
      },
      decoration: InputDecoration(
        labelText: label,
        hintText: hint,
        hintStyle: const TextStyle(color: Color(0xFF9AA6B7), fontSize: 13),
        labelStyle: const TextStyle(
          color: Color(0xFF64748B),
          fontWeight: FontWeight.w600,
        ),
        prefixIcon: Icon(icon, color: color, size: 23),
        filled: true,
        fillColor: const Color(0xFFF3F6FC),
        contentPadding: const EdgeInsets.symmetric(
          vertical: 19,
          horizontal: 15,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: const BorderSide(color: Color(0xFFE8EEF6)),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(15),
          borderSide: BorderSide(color: color, width: 1.5),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: background,
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // HEADER
            const Text(
              'Find your trip',
              style: TextStyle(
                color: navy,
                fontSize: 27,
                fontWeight: FontWeight.w900,
                letterSpacing: -0.6,
              ),
            ),

            const SizedBox(height: 7),

            const Text(
              'Where would you like to go today?',
              style: TextStyle(color: Color(0xFF8290A3), fontSize: 14),
            ),

            const SizedBox(height: 25),

            // SEARCH CARD
            Container(
              padding: const EdgeInsets.all(19),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: const Color(0xFFE8EEF6)),
                boxShadow: [
                  BoxShadow(
                    color: navy.withOpacity(0.045),
                    blurRadius: 20,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // CARD HEADER
                  Row(
                    children: [
                      Container(
                        width: 43,
                        height: 43,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEAF2FF),
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: const Icon(
                          Icons.route_rounded,
                          color: blue,
                          size: 24,
                        ),
                      ),

                      const SizedBox(width: 12),

                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Plan your journey',
                              style: TextStyle(
                                color: navy,
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            SizedBox(height: 3),
                            Text(
                              'Choose your locations',
                              style: TextStyle(
                                color: Color(0xFF8995A7),
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 25),

                  // LOCATION FIELDS
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 27,
                        child: Column(
                          children: [
                            Container(
                              width: 13,
                              height: 13,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: blue,
                                border: Border.all(
                                  color: const Color(0xFFDCEAFF),
                                  width: 3,
                                ),
                              ),
                            ),

                            Container(
                              width: 2,
                              height: 65,
                              margin: const EdgeInsets.symmetric(vertical: 3),
                              color: const Color(0xFFCADCF5),
                            ),

                            const Icon(
                              Icons.location_on_rounded,
                              color: orange,
                              size: 23,
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(width: 10),

                      Expanded(
                        child: Column(
                          children: [
                            locationField(
                              label: 'Departure',
                              hint: 'Where are you starting?',
                              icon: Icons.trip_origin_rounded,
                              controller: departureController,
                              color: blue,
                            ),

                            const SizedBox(height: 16),

                            locationField(
                              label: 'Destination',
                              hint: 'Where do you want to go?',
                              icon: Icons.location_on_outlined,
                              controller: destinationController,
                              color: orange,
                              action: TextInputAction.search,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 17),

                  // SWAP LOCATIONS
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: swapLocations,
                      icon: const Icon(
                        Icons.swap_vert_rounded,
                        color: blue,
                        size: 21,
                      ),
                      label: const Text(
                        'Swap locations',
                        style: TextStyle(
                          color: blue,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 12),

                  // SEARCH BUTTON
                  SizedBox(
                    width: double.infinity,
                    height: 55,
                    child: ElevatedButton(
                      onPressed: searchTrip,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: blue,
                        foregroundColor: Colors.white,
                        elevation: 4,
                        shadowColor: blue.withOpacity(0.25),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.search_rounded, size: 23),
                          SizedBox(width: 10),
                          Text(
                            'Search Trips',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w900,
                            ),
                          ),
                          SizedBox(width: 8),
                          Icon(Icons.arrow_forward_rounded, size: 19),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 30),

            // RESULTS HEADER
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Search Results',
                  style: TextStyle(
                    color: navy,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                  ),
                ),

                if (hasSearched)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 11,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF0E0),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Text(
                      'Awaiting routes',
                      style: TextStyle(
                        color: Color(0xFFC46B1C),
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 14),

            // EMPTY STATE
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                border: Border.all(color: const Color(0xFFE8EEF6)),
              ),
              child: Column(
                children: [
                  Container(
                    width: 76,
                    height: 76,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEAF2FF),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      hasSearched
                          ? Icons.manage_search_rounded
                          : Icons.directions_bus_rounded,
                      color: blue,
                      size: 37,
                    ),
                  ),

                  const SizedBox(height: 16),

                  Text(
                    hasSearched
                        ? 'No results available yet'
                        : 'Your next trip awaits!',
                    style: const TextStyle(
                      color: navy,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                    textAlign: TextAlign.center,
                  ),

                  const SizedBox(height: 8),

                  Text(
                    hasSearched
                        ? 'Route search is ready, but available '
                              'transport routes are not connected yet.'
                        : 'Enter your departure and destination '
                              'to start exploring available routes.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Color(0xFF8995A7),
                      fontSize: 12,
                      height: 1.6,
                    ),
                  ),

                  const SizedBox(height: 16),

                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 13,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF2E6),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lightbulb_outline_rounded,
                          color: orange,
                          size: 17,
                        ),
                        SizedBox(width: 7),
                        Text(
                          'Discover your way with DARB',
                          style: TextStyle(
                            color: Color(0xFF9B5B20),
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 25),

            // FOOTER
            const Center(
              child: Text(
                'DARB  •  Your way, your journey.',
                style: TextStyle(
                  color: Color(0xFF9AA6B7),
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.4,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
