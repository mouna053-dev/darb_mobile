import 'package:flutter/material.dart';
import 'package:darb/app_colors.dart';
import 'package:darb/bus_core.dart';

class StudentSearchScreen extends StatefulWidget {
  const StudentSearchScreen({
    super.key,
    this.stops = const <BusStop>[],
    this.onShowOnMap,
  });

  /// Stops of the line in OUTBOUND order. Provided by the backend.
  final List<BusStop> stops;

  /// Called with the boarding and destination stops when the student wants to
  /// follow the bus on the map.
  final void Function(BusStop from, BusStop to)? onShowOnMap;

  @override
  State<StudentSearchScreen> createState() => _StudentSearchScreenState();
}

class _StudentSearchScreenState extends State<StudentSearchScreen> {
  BusStop? _from;
  BusStop? _to;
  bool _searched = false;

  @override
  void didUpdateWidget(covariant StudentSearchScreen oldWidget) {
    super.didUpdateWidget(oldWidget);

    // Forget choices whose stop no longer exists in the new line.
    final bool fromGone =
        _from != null && !widget.stops.any((BusStop s) => s.id == _from!.id);
    final bool toGone =
        _to != null && !widget.stops.any((BusStop s) => s.id == _to!.id);

    if (fromGone || toGone) {
      setState(() {
        if (fromGone) _from = null;
        if (toGone) _to = null;
        _searched = false;
      });
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(text),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppColors.navy,
        ),
      );
  }

  Future<void> _pick({required bool isFrom}) async {
    if (widget.stops.isEmpty) {
      _message('No stops are available yet.');
      return;
    }

    final BusStop? picked = await showModalBottomSheet<BusStop>(
      context: context,
      backgroundColor: AppColors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (BuildContext sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                child: Text(
                  isFrom ? 'Choose departure stop' : 'Choose destination stop',
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: widget.stops.length,
                  itemBuilder: (BuildContext context, int i) {
                    final BusStop stop = widget.stops[i];
                    return ListTile(
                      leading: CircleAvatar(
                        radius: 14,
                        backgroundColor: AppColors.surfaceTint,
                        child: Text(
                          '${i + 1}',
                          style: const TextStyle(
                            color: AppColors.navy,
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                      title: Text(
                        stop.name,
                        style: const TextStyle(
                          color: AppColors.navy,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () => Navigator.pop(sheetContext, stop),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );

    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = picked;
      } else {
        _to = picked;
      }
      _searched = false;
    });
  }

  void _swap() {
    setState(() {
      final BusStop? previousFrom = _from;
      _from = _to;
      _to = previousFrom;
      _searched = false;
    });
  }

  void _search() {
    final BusStop? from = _from;
    final BusStop? to = _to;

    if (from == null || to == null) {
      _message('Please choose a departure and a destination.');
      return;
    }
    if (from.id == to.id) {
      _message('Departure and destination must be different.');
      return;
    }
    setState(() => _searched = true);
  }

  int _indexOf(BusStop stop) =>
      widget.stops.indexWhere((BusStop s) => s.id == stop.id);

  /// Stops traveled between [from] and [to], in travel order.
  List<BusStop>? _pathBetween(BusStop from, BusStop to) {
    final int fromIndex = _indexOf(from);
    final int toIndex = _indexOf(to);
    if (fromIndex < 0 || toIndex < 0 || fromIndex == toIndex) return null;

    if (fromIndex < toIndex) {
      return widget.stops.sublist(fromIndex, toIndex + 1);
    }
    return widget.stops
        .sublist(toIndex, fromIndex + 1)
        .reversed
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final BusStop? from = _from;
    final BusStop? to = _to;
    final List<BusStop>? path = (_searched && from != null && to != null)
        ? _pathBetween(from, to)
        : null;

    return Container(
      color: AppColors.background,
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 30),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Where would you like to go today?',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Choose your stops to see the trip on the bus line.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 22),
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(24),
                border: Border.all(color: AppColors.border),
                boxShadow: <BoxShadow>[
                  BoxShadow(
                    color: AppColors.navy.withValues(alpha: 0.045),
                    blurRadius: 20,
                    offset: const Offset(0, 7),
                  ),
                ],
              ),
              child: Column(
                children: <Widget>[
                  _StopPickerField(
                    label: 'Departure',
                    placeholder: 'Choose your boarding stop',
                    value: from?.name,
                    icon: Icons.trip_origin_rounded,
                    color: AppColors.lightBlue,
                    onTap: () => _pick(isFrom: true),
                  ),
                  const SizedBox(height: 12),
                  _StopPickerField(
                    label: 'Destination',
                    placeholder: 'Choose your destination stop',
                    value: to?.name,
                    icon: Icons.location_on_rounded,
                    color: AppColors.orange,
                    onTap: () => _pick(isFrom: false),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: _swap,
                      icon: const Icon(
                        Icons.swap_vert_rounded,
                        color: AppColors.lightBlue,
                        size: 21,
                      ),
                      label: const Text(
                        'Swap locations',
                        style: TextStyle(
                          color: AppColors.lightBlue,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton.icon(
                      onPressed: _search,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.orange,
                        foregroundColor: AppColors.white,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.search_rounded, size: 22),
                      label: const Text(
                        'Search trips',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 28),
            const Text(
              'Search results',
              style: TextStyle(
                color: AppColors.navy,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 14),
            if (path != null && from != null && to != null)
              _ResultCard(
                path: path,
                returning: _indexOf(from) > _indexOf(to),
                onShowOnMap: widget.onShowOnMap == null
                    ? null
                    : () => widget.onShowOnMap!(from, to),
              )
            else
              _EmptyResults(noStops: widget.stops.isEmpty, searched: _searched),
            const SizedBox(height: 24),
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

class _StopPickerField extends StatelessWidget {
  const _StopPickerField({
    required this.label,
    required this.placeholder,
    required this.value,
    required this.icon,
    required this.color,
    required this.onTap,
  });

  final String label;
  final String placeholder;
  final String? value;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final bool hasValue = value != null;

    return Material(
      color: AppColors.background,
      borderRadius: BorderRadius.circular(15),
      child: InkWell(
        borderRadius: BorderRadius.circular(15),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: hasValue ? color.withValues(alpha: 0.5) : AppColors.border,
            ),
          ),
          child: Row(
            children: <Widget>[
              Icon(icon, color: color, size: 23),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      label,
                      style: TextStyle(
                        color: color,
                        fontSize: 10,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      value ?? placeholder,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: hasValue
                            ? AppColors.navy
                            : AppColors.textSecondary,
                        fontSize: 14,
                        fontWeight: hasValue
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.textSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({
    required this.path,
    required this.returning,
    required this.onShowOnMap,
  });

  final List<BusStop> path;
  final bool returning;
  final VoidCallback? onShowOnMap;

  @override
  Widget build(BuildContext context) {
    final int hops = path.length - 1;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: AppColors.surfaceTint,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  returning ? 'Return direction' : 'Outbound direction',
                  style: const TextStyle(
                    color: AppColors.navy,
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '$hops ${hops == 1 ? 'stop' : 'stops'} to ride',
                style: const TextStyle(
                  color: AppColors.textSecondary,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < path.length; i++)
            Padding(
              padding: EdgeInsets.only(bottom: i == path.length - 1 ? 0 : 10),
              child: Row(
                children: <Widget>[
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: i == 0
                          ? AppColors.lightBlue
                          : (i == path.length - 1
                                ? AppColors.orange
                                : AppColors.white),
                      border: Border.all(
                        color: i == 0 || i == path.length - 1
                            ? AppColors.white
                            : AppColors.navy.withValues(alpha: 0.4),
                        width: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      path[i].name,
                      style: TextStyle(
                        color: AppColors.navy,
                        fontSize: 14,
                        fontWeight: i == 0 || i == path.length - 1
                            ? FontWeight.w800
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (onShowOnMap != null) ...<Widget>[
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton.icon(
                onPressed: onShowOnMap,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.navy,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: const Icon(Icons.map_rounded, size: 20),
                label: const Text(
                  'Track the bus on the map',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _EmptyResults extends StatelessWidget {
  const _EmptyResults({required this.noStops, required this.searched});

  final bool noStops;
  final bool searched;

  @override
  Widget build(BuildContext context) {
    final String title = noStops
        ? 'No bus line yet'
        : (searched ? 'No trip found' : 'Your next trip awaits!');
    final String text = noStops
        ? 'Bus lines and stops will appear here as soon as they are available.'
        : (searched
              ? 'We could not find a trip between these two stops.'
              : 'Choose your departure and destination stops to see your trip.');

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 28),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        children: <Widget>[
          Container(
            width: 72,
            height: 72,
            decoration: const BoxDecoration(
              color: AppColors.surfaceTint,
              shape: BoxShape.circle,
            ),
            child: Icon(
              searched
                  ? Icons.manage_search_rounded
                  : Icons.directions_bus_rounded,
              color: AppColors.lightBlue,
              size: 36,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.navy,
              fontWeight: FontWeight.w900,
              fontSize: 16,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textSecondary,
              fontSize: 12,
              height: 1.6,
            ),
          ),
        ],
      ),
    );
  }
}
