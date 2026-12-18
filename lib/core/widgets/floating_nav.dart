import 'package:flutter/widgets.dart';

/// Gap between the screen's bottom edge and the floating nav pill used by the
/// customer, rider and admin shells.
const double kFloatingNavBottom = 24;

/// Height of the floating nav pill (and the customer shell's plus button).
const double kFloatingNavHeight = 56;

/// Breathing room kept between the last scrollable item and the nav pill.
const double kFloatingNavGap = 16;

/// Bottom padding a scrollable tab inside a shell needs so its last item can
/// scroll fully above the floating nav. Includes the bottom safe-area inset
/// (which is already zero when the caller sits inside a [SafeArea]).
double floatingNavClearance(BuildContext context) =>
    kFloatingNavBottom + kFloatingNavHeight + kFloatingNavGap + MediaQuery.paddingOf(context).bottom;
