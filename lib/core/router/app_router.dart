import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/admin/admin_shell.dart';
import '../../features/admin/orders/admin_order_detail_page.dart';
import '../../features/admin/orders/admin_create_order_page.dart';
import '../../features/auth/forgot_password_page.dart';
import '../../features/auth/otp_verify_page.dart';
import '../../features/auth/personal_details_page.dart';
import '../../features/auth/set_password_page.dart';
import '../../features/auth/sign_in_page.dart';
import '../../features/auth/signup_page.dart';
import '../../models/auth.dart';
import '../../features/home/home_shell.dart';
import '../../features/notifications/notifications_page.dart';
import '../../features/orders/order_detail_page.dart';
import '../../features/rider/deliveries/rider_order_detail_page.dart';
import '../../features/rider/rider_shell.dart';
import '../../features/tracking/track_result_page.dart';
import '../../features/offers/offers_pages.dart';
import '../../features/welcome/welcome_page.dart';
import '../links/pending_campaign.dart';
import '../links/web_links.dart';
import '../../models/user.dart';
import '../../providers/auth_provider.dart';

class _AuthRouterRefresh extends ChangeNotifier {
  _AuthRouterRefresh(Ref ref) {
    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (previous?.status != next.status ||
          previous?.mustSetPassword != next.mustSetPassword) {
        notifyListeners();
      }
    });
  }
}

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = _AuthRouterRefresh(ref);

  return GoRouter(
    initialLocation: '/welcome',
    refreshListenable: refresh,
    redirect: (context, state) {
      // godelivery.com.np links (App Links / Universal Links) arrive here as
      // web paths: map them to app screens and keep any promo code.
      final mapped = appLocationForWebLink(
        state.uri,
        onCampaignCode: (code) =>
            ref.read(pendingCampaignProvider.notifier).set(code),
      );
      if (mapped != null) return mapped;

      final auth = ref.read(authControllerProvider);
      final loc = state.matchedLocation;

      if (auth.isLoading) return null;

      // Signed in with a signup-required session: finishing signup is the
      // only way forward (the details page offers a way to sign out).
      if (auth.isSignupRequired) {
        return loc == '/sign-in/details' ? null : '/sign-in/details';
      }

      final isAuthEntryRoute = loc == '/welcome' || loc.startsWith('/sign-in');
      if (!auth.isAuthenticated) {
        if (loc.startsWith('/home') ||
            loc.startsWith('/orders') ||
            loc.startsWith('/admin') ||
            loc.startsWith('/rider')) {
          return '/welcome';
        }
        if (loc == '/sign-in/details' || loc == '/sign-in/set-password') {
          return '/sign-in';
        }
        return null;
      }

      // Signed in with a code on an account without a password: set one
      // before anything else.
      if (auth.mustSetPassword) {
        return loc == '/sign-in/set-password' ? null : '/sign-in/set-password';
      }

      final role = auth.user?.role;
      if (role == UserRole.admin) {
        if (isAuthEntryRoute ||
            loc.startsWith('/home') ||
            loc.startsWith('/rider')) {
          return '/admin';
        }
        return null;
      }
      if (role == UserRole.rider) {
        if (isAuthEntryRoute ||
            loc.startsWith('/home') ||
            loc.startsWith('/admin')) {
          return '/rider';
        }
        return null;
      }
      if (loc.startsWith('/admin') || loc.startsWith('/rider')) return '/home';
      if (isAuthEntryRoute) return '/home';
      return null;
    },
    routes: [
      GoRoute(
        path: '/welcome',
        builder: (context, state) => const WelcomePage(),
      ),
      GoRoute(
        path: '/track/:trackingNumber',
        builder: (context, state) => TrackResultPage(
          trackingNumber: state.pathParameters['trackingNumber']!,
        ),
      ),
      GoRoute(path: '/offers', builder: (context, state) => const OffersPage()),
      GoRoute(
        path: '/offers/:slug',
        builder: (context, state) =>
            OfferDetailPage(slug: state.pathParameters['slug']!),
      ),
      GoRoute(
        path: '/sign-in',
        builder: (context, state) => const SignInPage(),
      ),
      GoRoute(
        path: '/sign-in/code',
        builder: (context, state) =>
            OtpVerifyPage(args: state.extra as CodeVerifyArgs),
      ),
      GoRoute(
        path: '/sign-in/signup',
        builder: (context, state) =>
            SignupPage(prefill: state.extra as IdentifyResult?),
      ),
      GoRoute(
        path: '/sign-in/set-password',
        builder: (context, state) => const SetPasswordPage(),
      ),
      GoRoute(
        path: '/sign-in/details',
        builder: (context, state) => const PersonalDetailsPage(),
      ),
      GoRoute(
        path: '/sign-in/forgot',
        builder: (context, state) =>
            ForgotPasswordPage(initialIdentifier: state.extra as String?),
      ),
      GoRoute(
        path: '/sign-in/reset',
        builder: (context, state) =>
            ResetPasswordPage(identifier: state.extra as String),
      ),
      GoRoute(path: '/home', builder: (context, state) => const HomeShell()),
      GoRoute(
        path: '/home/notifications',
        builder: (context, state) => const NotificationsPage(),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) =>
            OrderDetailPage(orderId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/admin', builder: (context, state) => const AdminShell()),
      GoRoute(
        path: '/admin/orders/new',
        builder: (context, state) => const AdminCreateOrderPage(),
      ),
      GoRoute(
        path: '/admin/orders/:id',
        builder: (context, state) =>
            AdminOrderDetailPage(orderId: state.pathParameters['id']!),
      ),
      GoRoute(path: '/rider', builder: (context, state) => const RiderShell()),
      GoRoute(
        path: '/rider/orders/:id',
        builder: (context, state) =>
            RiderOrderDetailPage(orderId: state.pathParameters['id']!),
      ),
      GoRoute(
        path: '/rider/notifications',
        builder: (context, state) => const NotificationsPage(),
      ),
      GoRoute(
        path: '/admin/notifications',
        builder: (context, state) => const NotificationsPage(),
      ),
    ],
  );
});
