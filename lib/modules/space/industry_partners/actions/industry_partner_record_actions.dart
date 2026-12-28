import 'package:flutter/material.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/space/industry_partners/screens/industry_partner_section_state.dart';
import 'package:my_finance/modules/space/services/workspace_data_notifier.dart';

/// CRUD actions for the four industry-partner record types, shared by their section screens.
extension CompaniesScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> companyFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> saveCompanyEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await industryPartnersService.updateCompany(existing['id'].toString(), name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    } else {
      await industryPartnersService.createCompany(name,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        website: website.isEmpty ? null : website, address: address.isEmpty ? null : address,
        country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deleteCompaniesRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${appText(context, 'Delete', 'Delete')} ${appText(context, 'Company', 'Company')}?'),
        content: Text('${appText(context, 'Delete', 'Delete')} "${row['name']}"? ${appText(context, 'This action cannot be undone.', 'This action cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Company', row['id'].toString());
      WorkspaceDataNotifier.notifyChanged();
      await refreshRecords();
      if (mounted) showMessage(appText(context, 'Company deleted successfully.', 'Company deleted successfully.'));
    } catch (error) {
      if (mounted) showMessage('${appText(context, 'Could not delete Company.', 'Could not delete Company.')} $error');
    }
  }
}

extension LabelsScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> labelFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'labelCompanyId': existing?['company_id'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
  };

  Future<void> saveLabelEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final companyId = data['labelCompanyId']?.toString() ?? '';
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    if (existing != null) {
      await industryPartnersService.updateLabel(existing['id'].toString(), name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    } else {
      await industryPartnersService.createLabel(name, companyId: companyId,
        website: website.isEmpty ? null : website,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone, notes: notes);
    }
  }

  Future<void> deleteLabelsRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${appText(context, 'Delete', 'Delete')} ${appText(context, 'Label', 'Label')}?'),
        content: Text('${appText(context, 'Delete', 'Delete')} "${row['name']}"? ${appText(context, 'This action cannot be undone.', 'This action cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Label', row['id'].toString());
      WorkspaceDataNotifier.notifyChanged();
      await refreshRecords();
      if (mounted) showMessage(appText(context, 'Label deleted successfully.', 'Label deleted successfully.'));
    } catch (error) {
      if (mounted) showMessage('${appText(context, 'Could not delete Label.', 'Could not delete Label.')} $error');
    }
  }
}

extension PublishersScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> publisherFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> savePublisherEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await industryPartnersService.updatePublisher(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else {
      await industryPartnersService.createPublisher(name,
        website: website.isEmpty ? null : website, contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deletePublishersRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${appText(context, 'Delete', 'Delete')} ${appText(context, 'Publisher', 'Publisher')}?'),
        content: Text('${appText(context, 'Delete', 'Delete')} "${row['name']}"? ${appText(context, 'This action cannot be undone.', 'This action cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Publisher', row['id'].toString());
      WorkspaceDataNotifier.notifyChanged();
      await refreshRecords();
      if (mounted) showMessage(appText(context, 'Publisher deleted successfully.', 'Publisher deleted successfully.'));
    } catch (error) {
      if (mounted) showMessage('${appText(context, 'Could not delete Publisher.', 'Could not delete Publisher.')} $error');
    }
  }
}

extension DistributorsScreenCrud on IndustryPartnersSectionState {
  Map<String, Object?> distributorFormValues(Map<String, Object?>? existing) => {
    'name': existing?['name'],
    'notes': existing?['notes'],
    'website': existing?['website'],
    'portalUrl': existing?['portal_url'],
    'contactPerson': existing?['contact_person'],
    'email': existing?['email'],
    'phone': existing?['phone'],
    'address': existing?['address'],
    'country': existing?['country'],
  };

  Future<void> saveDistributorEntry(String kind, Map<String, Object?> data, {Map<String, Object?>? existing}) async {
    final name = data['name'] as String? ?? '';
    final rawNotes = (data['notes'] as String? ?? '').trim();
    final notes = rawNotes.isEmpty ? null : rawNotes;
    final website = (data['website'] as String? ?? '').trim();
    final portalUrl = (data['portalUrl'] as String? ?? '').trim();
    final contactPerson = (data['contactPerson'] as String? ?? '').trim();
    final email = (data['email'] as String? ?? '').trim();
    final phone = (data['phone'] as String? ?? '').trim();
    final address = (data['address'] as String? ?? '').trim();
    final country = (data['country'] as String? ?? '').trim();
    if (existing != null) {
      await industryPartnersService.updateDistributor(existing['id'].toString(), name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    } else {
      await industryPartnersService.createDistributor(name,
        website: website.isEmpty ? null : website, portalUrl: portalUrl.isEmpty ? null : portalUrl,
        contactPerson: contactPerson.isEmpty ? null : contactPerson,
        email: email.isEmpty ? null : email, phone: phone.isEmpty ? null : phone,
        address: address.isEmpty ? null : address, country: country.isEmpty ? null : country, notes: notes);
    }
  }

  Future<void> deleteDistributorsRecord(Map<String, Object?> row) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('${appText(context, 'Delete', 'Delete')} ${appText(context, 'Distributor', 'Distributor')}?'),
        content: Text('${appText(context, 'Delete', 'Delete')} "${row['name']}"? ${appText(context, 'This action cannot be undone.', 'This action cannot be undone.')}'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: Text(appText(context, 'Cancel', 'Cancel'))),
          FilledButton(onPressed: () => Navigator.pop(dialogContext, true), child: Text(appText(context, 'Delete', 'Delete'))),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await industryPartnersService.deleteRecord('Distributor', row['id'].toString());
      WorkspaceDataNotifier.notifyChanged();
      await refreshRecords();
      if (mounted) showMessage(appText(context, 'Distributor deleted successfully.', 'Distributor deleted successfully.'));
    } catch (error) {
      if (mounted) showMessage('${appText(context, 'Could not delete Distributor.', 'Could not delete Distributor.')} $error');
    }
  }
}
