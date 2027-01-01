import 'package:flutter/foundation.dart';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// App ki aam preferences ko SharedPreferences mein save aur load karta hai.
class GeneralPreferences {
  GeneralPreferences._();
  static final GeneralPreferences instance = GeneralPreferences._();
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Preference update hone par UI listeners ko refresh signal deta hai.
  void _notifyChanged() => revision.value++;

  static const _dateFormatKey = 'general_date_format';
  static const _weekStartKey = 'general_week_start';
  static const _numberFormatKey = 'general_number_format';
  static const _rememberWalletKey = 'general_remember_wallet';
  static const _defaultDateKey = 'general_default_date';
  static const _deleteConfirmKey = 'general_delete_confirmation';
  static const _hideBalancesKey = 'general_hide_balances';
  static const _hapticsKey = 'general_haptic_feedback';
  static const _profileNameKey = 'general_profile_name';
  static const _profilePhotoKey = 'general_profile_photo_path';
  static const _profileVerifiedBadgeKey = 'general_profile_verified_badge';

  Future<String> get profileName async =>
      (await SharedPreferences.getInstance()).getString(_profileNameKey) ?? '';
  Future<void> setProfileName(String value) async {
    await (await SharedPreferences.getInstance()).setString(_profileNameKey, value.trim());
    _notifyChanged();
  }

  Future<bool> get profileVerifiedBadge async =>
      (await SharedPreferences.getInstance()).getBool(_profileVerifiedBadgeKey) ?? true;

  Future<void> setProfileVerifiedBadge(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_profileVerifiedBadgeKey, value);
    _notifyChanged();
  }

  Future<String> get profilePhotoPath async =>
      (await SharedPreferences.getInstance()).getString(_profilePhotoKey) ?? '';

  Future<void> setProfilePhotoPath(String value) async {
    final preferences = await SharedPreferences.getInstance();
    final oldPath = preferences.getString(_profilePhotoKey) ?? '';
    await preferences.setString(_profilePhotoKey, value);
    if (oldPath.isNotEmpty && oldPath != value) {
      try {
        final oldFile = File(oldPath);
        if (await oldFile.exists()) await oldFile.delete();
      } catch (_) {}
    }
    _notifyChanged();
  }

  Widget personalizedHeaderTitle(BuildContext context, Widget fallback) =>
      ValueListenableBuilder<int>(
        valueListenable: revision,
        builder: (context, _, __) => FutureBuilder<String>(
          future: profileName,
          builder: (context, nameSnapshot) {
            final name = nameSnapshot.data?.trim() ?? '';
            if (name.isEmpty) return fallback;
            return FutureBuilder<String>(
              future: profilePhotoPath,
              builder: (context, photoSnapshot) {
                final photoPath = photoSnapshot.data ?? '';
                final hasPhoto = photoPath.isNotEmpty && File(photoPath).existsSync();
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(
                      radius: 14,
                      backgroundColor: Theme.of(context).colorScheme.primaryContainer,
                      backgroundImage: hasPhoto ? FileImage(File(photoPath)) : null,
                      child: hasPhoto ? null : Icon(
                        Icons.person_rounded,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                            ),
                          ),
                          const SizedBox(width: 5),
                          FutureBuilder<bool>(
                            future: profileVerifiedBadge,
                            builder: (context, badgeSnapshot) => badgeSnapshot.data == true
                                ? Transform.translate(
                                    offset: const Offset(0, 2),
                                    child: Icon(
                                      Icons.verified_rounded,
                                      size: 17,
                                      color: Theme.of(context).colorScheme.primary,
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
      );

  Future<String> get dateFormat async =>
      (await SharedPreferences.getInstance()).getString(_dateFormatKey) ?? 'dd/MM/yyyy';
  Future<void> setDateFormat(String value) async {
    await (await SharedPreferences.getInstance()).setString(_dateFormatKey, value);
    _notifyChanged();
  }

  Future<String> get weekStart async =>
      (await SharedPreferences.getInstance()).getString(_weekStartKey) ?? 'Monday';
  Future<void> setWeekStart(String value) async {
    await (await SharedPreferences.getInstance()).setString(_weekStartKey, value);
    _notifyChanged();
  }

  Future<String> get numberFormat async =>
      (await SharedPreferences.getInstance()).getString(_numberFormatKey) ?? '1,234.56';
  Future<void> setNumberFormat(String value) async {
    await (await SharedPreferences.getInstance()).setString(_numberFormatKey, value);
    _notifyChanged();
  }

  Future<bool> get rememberWallet async =>
      (await SharedPreferences.getInstance()).getBool(_rememberWalletKey) ?? true;
  Future<void> setRememberWallet(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_rememberWalletKey, value);
    _notifyChanged();
  }

  Future<String> get defaultDate async =>
      (await SharedPreferences.getInstance()).getString(_defaultDateKey) ?? 'Today';
  Future<void> setDefaultDate(String value) async {
    await (await SharedPreferences.getInstance()).setString(_defaultDateKey, value);
    _notifyChanged();
  }

  Future<bool> get deleteConfirmation async =>
      (await SharedPreferences.getInstance()).getBool(_deleteConfirmKey) ?? true;
  Future<void> setDeleteConfirmation(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_deleteConfirmKey, value);
    _notifyChanged();
  }

  Future<bool> get hideBalances async =>
      (await SharedPreferences.getInstance()).getBool(_hideBalancesKey) ?? false;
  Future<void> setHideBalances(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_hideBalancesKey, value);
    _notifyChanged();
  }

  Future<bool> get hapticFeedback async =>
      (await SharedPreferences.getInstance()).getBool(_hapticsKey) ?? true;
  Future<void> setHapticFeedback(bool value) async {
    await (await SharedPreferences.getInstance()).setBool(_hapticsKey, value);
    _notifyChanged();
  }

  Future<void> reset() async {
    final p = await SharedPreferences.getInstance();
    for (final key in [_dateFormatKey,_weekStartKey,_numberFormatKey,_rememberWalletKey,_defaultDateKey,_deleteConfirmKey,_hideBalancesKey,_hapticsKey,_profileNameKey,_profilePhotoKey,_profileVerifiedBadgeKey]) {
      await p.remove(key);
    }
    _notifyChanged();
  }
}
