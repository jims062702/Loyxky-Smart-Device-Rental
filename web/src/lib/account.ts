/**
 * The signed-in admin's own login (Firebase Auth). Same steps as mobile/lib/admin/account.dart.
 * Admin rights follow the account's uid (admins/{uid}), so a new email or password never loses them.
 */
import { EmailAuthProvider, reauthenticateWithCredential, updatePassword, verifyBeforeUpdateEmail, type User } from 'firebase/auth';
import { auth } from './firebase';

/** Firebase asks for the current password again before a password or email change. */
async function confirmPassword(currentPassword: string): Promise<User> {
  const user = auth.currentUser;
  if (!user?.email) throw new Error('Not signed in');
  await reauthenticateWithCredential(user, EmailAuthProvider.credential(user.email, currentPassword));
  return user;
}

/** Takes effect at once. Other devices on this account must sign in again with the new password. */
export async function changePassword(currentPassword: string, newPassword: string) {
  const user = await confirmPassword(currentPassword);
  await updatePassword(user, newPassword);
}

/** Sends a confirmation link to the new address. The email changes only when that link is opened. */
export async function changeEmail(currentPassword: string, newEmail: string) {
  const user = await confirmPassword(currentPassword);
  await verifyBeforeUpdateEmail(user, newEmail.trim());
}

export const isValidEmail = (v: string) => /^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(v.trim());

/** A plain-language reason for a failed change. */
export function accountErrorText(e: unknown): string {
  const code = (e as { code?: string }).code?.replace(/^auth\//, '');
  switch (code) {
    case 'wrong-password':
    case 'invalid-credential':
    case 'invalid-login-credentials':
    case 'user-mismatch':
      return 'Your current password is wrong.';
    case 'weak-password':
      return 'Use at least 6 characters.';
    case 'password-does-not-meet-requirements':
      return (e as Error).message || 'That password does not meet the requirements.';
    case 'email-already-in-use':
      return 'Another account already uses that email.';
    case 'invalid-email':
    case 'invalid-new-email':
      return 'That email address is not valid.';
    case 'too-many-requests':
      return 'Too many tries. Wait a few minutes, then try again.';
    case 'network-request-failed':
      return 'No internet connection. Connect, then try again.';
    case 'requires-recent-login':
      return 'Sign out and sign in again, then retry.';
    case 'operation-not-allowed':
      return 'Email changes are turned off for this Firebase project.';
    default:
      return (e as Error)?.message ?? String(e);
  }
}
