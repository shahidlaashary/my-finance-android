import 'dart:convert';
import 'dart:typed_data';
import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:my_finance/core/database/database_manager.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/modules/finance/services/transactions_service.dart';
import 'package:my_finance/modules/finance/services/wallet_service.dart';
import 'package:my_finance/modules/finance/services/party_service.dart';
import 'package:my_finance/modules/finance/services/category_service.dart';
import 'package:my_finance/modules/finance/services/loans_service.dart';
import 'package:my_finance/modules/finance/services/assets_service.dart';
import 'package:my_finance/modules/finance/models/loans_model.dart';
import 'package:my_finance/modules/finance/models/repayment_model.dart';
import 'package:my_finance/modules/finance/models/assets_model.dart';
import 'package:sqflite/sqflite.dart';

class FinanceImportExportScreen extends StatefulWidget {
  const FinanceImportExportScreen({super.key});
  @override
  State<FinanceImportExportScreen> createState() => _FinanceImportExportScreenState();
}

class _FinanceImportExportScreenState extends State<FinanceImportExportScreen> {
  static const types = ['All Records','Income','Expense','Transfer','Loan Given','Loan Taken','Loan Repayment Received','Loan Repayment Made','Loan Increase','Asset','Parties','Categories','Wallets','Reports'];
  static const ranges = ['All Time','This Month','Last Month','This Year','Custom Date Range'];
  String type = 'All Records', wallet = 'All Wallets', range = 'All Time', format = 'CSV';
  DateTimeRange? customRange;
  List<Map<String,dynamic>> wallets = [];
  bool busy = false;

  @override
  void initState() { super.initState(); _loadWallets(); }
  Future<void> _loadWallets() async {
    try { final rows = await WalletService.getWallets(includeArchived: true); if (mounted) setState(() => wallets = rows); } catch (_) {}
  }
  DateTimeRange _dates() {
    final n = DateTime.now();
    switch (range) {
      case 'This Month': return DateTimeRange(start: DateTime(n.year,n.month),end:n);
      case 'Last Month': return DateTimeRange(start:DateTime(n.year,n.month-1),end:DateTime(n.year,n.month,0,23,59,59));
      case 'This Year': return DateTimeRange(start:DateTime(n.year),end:n);
      default: return customRange ?? DateTimeRange(start:DateTime(1900),end:DateTime(2999));
    }
  }
  bool _dateOk(Map<String,dynamic> row) {
    if (range == 'All Time') return true;
    final raw = row['date'] ?? row['lending_date'] ?? row['repayment_date'] ?? row['purchase_date'] ?? row['action_date'] ?? row['created_at'];
    final date = DateTime.tryParse(raw?.toString() ?? '');
    if (date == null) return false;
    final d = _dates();
    return !date.isBefore(DateTime(d.start.year,d.start.month,d.start.day)) && !date.isAfter(DateTime(d.end.year,d.end.month,d.end.day,23,59,59));
  }
  Future<List<Map<String,dynamic>>> _getRows(DatabaseExecutor db) async {
    final tables = <String>[];
    if (type == 'All Records' || ['Income','Expense','Transfer','Reports'].contains(type) || type.startsWith('Loan ')) tables.add('transactions');
    if (type == 'All Records') tables.addAll(['loans','loan_repayments','loan_adjustments']);
    if (type == 'Loan Given' || type == 'Loan Taken') tables.add('loans');
    if (type == 'Loan Repayment Received' || type == 'Loan Repayment Made') tables.add('loan_repayments');
    if (type == 'Loan Increase') tables.add('loan_adjustments');
    if (type == 'All Records' || type == 'Asset') tables.add('assets');
    if (type == 'All Records' || type == 'Parties') tables.add('parties');
    if (type == 'All Records' || type == 'Wallets') tables.add('wallets');
    if (type == 'All Records' || type == 'Categories') tables.add('app_settings');
    // Dependency records pehle export hon taa-ke restore/import ke waqt
    // parties aur wallets ke naam se linked records resolve ho saken.
    const dependencyOrder = ['wallets', 'parties', 'app_settings', 'loans', 'transactions', 'loan_adjustments', 'loan_repayments', 'assets'];
    tables.sort((a, b) => dependencyOrder.indexOf(a).compareTo(dependencyOrder.indexOf(b)));
    final output = <Map<String,dynamic>>[];
    for (final table in tables.toSet()) {
      List<Map<String,Object?>> records;
      try { records = await db.query(table); } catch (_) { continue; }
      for (final raw in records) {
        final row = Map<String,dynamic>.from(raw)..['_record_type'] = table;
        if (table == 'app_settings') {
          final key = row['setting_key']?.toString() ?? '';
          if (key != 'income_categories' && key != 'expense_categories') continue;
          if (type != 'All Records' && type != 'Categories') continue;
          try {
            final decoded = jsonDecode(row['setting_value']?.toString() ?? '[]');
            if (decoded is! List) continue;
            for (final category in decoded.whereType<Map>()) {
              final item = Map<String, dynamic>.from(category);
              output.add({
                '_record_type': 'categories',
                'type': key == 'income_categories' ? 'income' : 'expense',
                'name': item['name']?.toString() ?? '',
                'icon': item['icon']?.toString() ?? '',
              });
            }
          } catch (_) {}
          continue;
        }
        // Export mein foreign-key IDs ke bajaye readable names bhi rakhein,
        // taa-ke doosri device par records ko us device ke IDs se relink kiya ja sake.
        if (table == 'transactions') {
          final sourceWallet = await db.query('wallets', columns: ['name', 'currency'], where: 'id = ?', whereArgs: [row['wallet_id']], limit: 1);
          if (sourceWallet.isNotEmpty) {
            row['wallet'] = sourceWallet.first['name'];
            row['currency'] = sourceWallet.first['currency'];
          }
          final destinationId = row['to_wallet_id'];
          if (destinationId != null) {
            final destination = await db.query('wallets', columns: ['name', 'currency'], where: 'id = ?', whereArgs: [destinationId], limit: 1);
            if (destination.isNotEmpty) {
              row['destination wallet'] = destination.first['name'];
              row['destination currency'] = destination.first['currency'];
            }
          }
        } else if (table == 'loans') {
          row['type'] = row['loan_type'] == 'taken' ? 'Loan Taken' : 'Loan Given';
          final party = await db.query('parties', columns: ['name'], where: 'id = ?', whereArgs: [row['party_id']], limit: 1);
          if (party.isNotEmpty) row['party'] = party.first['name'];
          final linkedWallet = await db.query('wallets', columns: ['name'], where: 'id = ?', whereArgs: [row['wallet_id']], limit: 1);
          if (linkedWallet.isNotEmpty) row['wallet'] = linkedWallet.first['name'];
        } else if (table == 'loan_repayments') {
          final linkedLoans = await db.query('loans', columns: ['party_id', 'loan_type', 'currency'], where: 'id = ?', whereArgs: [row['loan_id']], limit: 1);
          if (linkedLoans.isNotEmpty) {
            final linkedLoan = linkedLoans.first;
            row['type'] = linkedLoan['loan_type'] == 'taken' ? 'Loan Repayment Made' : 'Loan Repayment Received';
            row['loan type'] = linkedLoan['loan_type'];
            final party = await db.query('parties', columns: ['name'], where: 'id = ?', whereArgs: [linkedLoan['party_id']], limit: 1);
            if (party.isNotEmpty) row['party'] = party.first['name'];
          }
          final linkedWallet = await db.query('wallets', columns: ['name', 'currency'], where: 'id = ?', whereArgs: [row['wallet_id']], limit: 1);
          if (linkedWallet.isNotEmpty) {
            row['wallet'] = linkedWallet.first['name'];
            row['currency'] = linkedWallet.first['currency'];
          }
        } else if (table == 'loan_adjustments') {
          final linkedLoans = await db.query('loans', columns: ['party_id', 'loan_type'], where: 'id = ?', whereArgs: [row['loan_id']], limit: 1);
          if (linkedLoans.isNotEmpty) {
            row['loan type'] = linkedLoans.first['loan_type'];
            final party = await db.query('parties', columns: ['name'], where: 'id = ?', whereArgs: [linkedLoans.first['party_id']], limit: 1);
            if (party.isNotEmpty) row['party'] = party.first['name'];
          }
          row['type'] = row['action_type'] == 'interest' ? 'interest' : 'increase';
          final linkedWallet = await db.query('wallets', columns: ['name', 'currency'], where: 'id = ?', whereArgs: [row['wallet_id']], limit: 1);
          if (linkedWallet.isNotEmpty) {
            row['wallet'] = linkedWallet.first['name'];
            row['currency'] = linkedWallet.first['currency'];
          }
        } else if (table == 'assets') {
          row['type'] = 'Asset';
          row['amount'] = row['purchase_price'];
          final linkedWallet = await db.query('wallets', columns: ['name'], where: 'id = ?', whereArgs: [row['wallet_id']], limit: 1);
          if (linkedWallet.isNotEmpty) row['wallet'] = linkedWallet.first['name'];
          final linkedPartyId = row['party_id'];
          if (linkedPartyId != null) {
            final linkedParty = await db.query('parties', columns: ['name'], where: 'id = ?', whereArgs: [linkedPartyId], limit: 1);
            if (linkedParty.isNotEmpty) row['party'] = linkedParty.first['name'];
          }
          final saleWalletId = row['sale_wallet_id'];
          if (saleWalletId != null) {
            final saleWallet = await db.query('wallets', columns: ['name'], where: 'id = ?', whereArgs: [saleWalletId], limit: 1);
            if (saleWallet.isNotEmpty) row['sale wallet'] = saleWallet.first['name'];
          }
          final salePartyId = row['sale_party_id'];
          if (salePartyId != null) {
            final saleParty = await db.query('parties', columns: ['name'], where: 'id = ?', whereArgs: [salePartyId], limit: 1);
            if (saleParty.isNotEmpty) row['sale party'] = saleParty.first['name'];
          }
          final linkedLoanIds = [row['linked_loan_id'], row['sale_linked_loan_id']]
              .where((id) => id != null)
              .map((id) => (id as num).toInt())
              .toSet();
          final linkedRepayments = <Map<String, dynamic>>[];
          for (final linkedLoanId in linkedLoanIds) {
            final repayments = await db.query('loan_repayments', where: 'loan_id = ?', whereArgs: [linkedLoanId], orderBy: 'repayment_date, id');
            for (final repayment in repayments) {
              final repaymentWallet = await db.query('wallets', columns: ['name'], where: 'id = ?', whereArgs: [repayment['wallet_id']], limit: 1);
              linkedRepayments.add({
                ...repayment,
                'original_loan_id': linkedLoanId,
                'wallet': repaymentWallet.isEmpty ? '' : repaymentWallet.first['name'],
              });
            }
          }
          row['linked_loan_repayments_json'] = jsonEncode(linkedRepayments);
        }
        if (table == 'transactions' && type != 'All Records' && type != 'Reports' && row['type'] != type) continue;
        if (table == 'loans' && type == 'Loan Given' && row['loan_type'] != 'given') continue;
        if (table == 'loans' && type == 'Loan Taken' && row['loan_type'] != 'taken') continue;
        if (table == 'loans' && (row['source_type']?.toString().isNotEmpty ?? false)) continue;
        if (table == 'loan_repayments' && type == 'Loan Repayment Received') {
          final loanRows = await db.query('loans', columns:['loan_type','source_type'], where:'id = ?', whereArgs:[row['loan_id']], limit:1);
          if (loanRows.isEmpty || loanRows.first['loan_type'] != 'given' || (loanRows.first['source_type']?.toString().isNotEmpty ?? false)) continue;
        }
        if (table == 'loan_repayments' && type == 'Loan Repayment Made') {
          final loanRows = await db.query('loans', columns:['loan_type'], where:'id = ?', whereArgs:[row['loan_id']], limit:1);
          if (loanRows.isEmpty || loanRows.first['loan_type'] != 'taken' || (loanRows.first['source_type']?.toString().isNotEmpty ?? false)) continue;
        }
        final selected = wallet == 'All Wallets' ? null : wallet;
        if (selected != null && ['transactions','loans','loan_repayments','loan_adjustments'].contains(table)) {
          if (row['wallet_id']?.toString() != selected && row['to_wallet_id']?.toString() != selected) continue;
        }
        if (table == 'wallets' && selected != null && row['id']?.toString() != selected) continue;
        if (_dateOk(row)) output.add(row);
      }
    }
    if (type == 'Reports') {
      final grouped = <String, Map<String, dynamic>>{};
      for (final row in output.where((r) => r['_record_type'] == 'transactions')) {
        final kind = row['type']?.toString() ?? 'Other';
        final category = row['category']?.toString() ?? '';
        final key = '$kind|$category';
        final item = grouped.putIfAbsent(key, () => {
          return {'record_type':'Report Summary','type':kind,'category':category,'transaction_count':0,'total_amount':0.0};
        });
        item['transaction_count'] = (item['transaction_count'] as int) + 1;
        item['total_amount'] = (item['total_amount'] as double) + ((row['amount'] as num?)?.toDouble() ?? 0);
      }
      return grouped.values.toList();
    }
    return output;
  }
  String _cell(Object? v) => '"${(v ?? '').toString().replaceAll('"','""')}"';
  String _csv(List<Map<String,dynamic>> rows) {
    if (rows.isEmpty) return 'Record Type\r\n';
    final cols = <String>[];
    for (final r in rows) { for (final k in r.keys) { if (!cols.contains(k)) cols.add(k); } }
    return [cols.map(_cell).join(','), ...rows.map((r) => cols.map((k) => _cell(r[k])).join(','))].join('\r\n');
  }
  String _xml(String s) => s.replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;').replaceAll("'","&apos;");
  String _col(int i) { var n=i+1, out=''; while(n>0){final x=(n-1)%26;out=String.fromCharCode(65+x)+out;n=(n-1)~/26;}return out; }
  List<int> _xlsx(List<Map<String,dynamic>> rows) {
    final cols=<String>[]; for(final r in rows){for(final k in r.keys){if(!cols.contains(k))cols.add(k);}}
    if(cols.isEmpty) cols.add('Record Type');
    final matrix=<List<String>>[cols,...rows.map((r)=>cols.map((k)=>r[k]?.toString()??'').toList())];
    final sheet=StringBuffer('<?xml version="1.0" encoding="UTF-8"?><worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>');
    for(var r=0;r<matrix.length;r++){sheet.write('<row r="${r+1}">');for(var c=0;c<matrix[r].length;c++){sheet.write('<c r="${_col(c)}${r+1}" t="inlineStr"><is><t xml:space="preserve">${_xml(matrix[r][c])}</t></is></c>');}sheet.write('</row>');}
    sheet.write('</sheetData></worksheet>');
    final a=Archive();
    void add(String n,String s){final b=utf8.encode(s);a.addFile(ArchiveFile(n,b.length,b));}
    add('[Content_Types].xml','<?xml version="1.0"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>');
    add('_rels/.rels','<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>');
    add('xl/workbook.xml','<?xml version="1.0"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Finance Data" sheetId="1" r:id="rId1"/></sheets></workbook>');
    add('xl/_rels/workbook.xml.rels','<?xml version="1.0"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>');
    add('xl/worksheets/sheet1.xml',sheet.toString());
    return ZipEncoder().encode(a);
  }
  List<List<String>> _readXlsx(List<int> bytes) {
    final a=ZipDecoder().decodeBytes(bytes), f=a.findFile('xl/worksheets/sheet1.xml');
    if(f==null) throw Exception('Excel sheet not found');
    final xml=utf8.decode(f.content as List<int>), result=<List<String>>[];
    for(final rm in RegExp(r'<row\b[^>]*>(.*?)</row>',dotAll:true).allMatches(xml)){
      final row=<String>[];
      for(final cm in RegExp(r'<c\b[^>]*>(.*?)</c>',dotAll:true).allMatches(rm.group(1)!)){
        final t=RegExp(r'<t(?:\s[^>]*)?>(.*?)</t>',dotAll:true).firstMatch(cm.group(1)!)?.group(1)??'';
        row.add(t.replaceAll('&amp;','&').replaceAll('&lt;','<').replaceAll('&gt;','>').replaceAll('&quot;','"').replaceAll('&apos;',"'"));
      } result.add(row);
    } return result;
  }
  List<List<String>> _readCsv(String s) {
    final rows=<List<String>>[]; var row=<String>[]; final cell=StringBuffer(); var quote=false;
    for(var i=0;i<s.length;i++){final c=s[i];if(c=='"'){if(quote&&i+1<s.length&&s[i+1]=='"'){cell.write('"');i++;}else{quote=!quote;}}
      else if(c==','&&!quote){row.add(cell.toString());cell.clear();}
      else if((c=='\n'||c=='\r')&&!quote){if(c=='\r'&&i+1<s.length&&s[i+1]=='\n')i++;row.add(cell.toString());cell.clear();if(row.any((x)=>x.isNotEmpty))rows.add(row);row=<String>[];}
      else{cell.write(c);}}
    row.add(cell.toString());if(row.any((x)=>x.isNotEmpty))rows.add(row);return rows;
  }
  Future<void> _export() async {
    setState(()=>busy=true);
    try {
      final rows=await _getRows(DatabaseManager.instance.database);
      final ext=format=='CSV'?'csv':'xlsx';
      final bytes=format=='CSV'?utf8.encode('\uFEFF${_csv(rows)}'):_xlsx(rows);
      final savedPath = await FilePicker.platform.saveFile(dialogTitle:'Export My Finance data',fileName:'my_finance_export.$ext',type:FileType.custom,allowedExtensions:[ext],bytes:Uint8List.fromList(bytes));
      if(mounted && savedPath != null) _message('Export completed.');
    } catch(e){_message('Export failed: $e');} finally{if(mounted)setState(()=>busy=false);}
  }
  Future<void> _import() async {
    setState(()=>busy=true);
    try {
      final pick=await FilePicker.platform.pickFiles(type:FileType.custom,allowedExtensions:['csv','xlsx'],withData:true);
      if(pick==null||pick.files.single.bytes==null)return;
      final f=pick.files.single;
      final data=f.extension?.toLowerCase()=='xlsx'?_readXlsx(f.bytes!):_readCsv(utf8.decode(f.bytes!,allowMalformed:true).replaceFirst('\uFEFF',''));
      if(data.length<2) throw Exception('No data rows found.');
      final headers=data.first.map((s)=>s.trim().toLowerCase()).toList();
      String val(List<String> row,List<String> keys){for(final k in keys){final i=headers.indexOf(k);if(i>=0&&i<row.length)return row[i].trim();}return '';}
      final importedLoanIds = <int, int>{};
      if(type=='Wallets'){
        var count=0;final db=DatabaseManager.instance.database;
        for(final row in data.skip(1)){final name=val(row,['name','wallet']);if(name.isEmpty)continue;
          final exists=await db.query('wallets',columns:['id'],where:'LOWER(name)=LOWER(?)',whereArgs:[name],limit:1);if(exists.isNotEmpty)continue;
          final balance=double.tryParse(val(row,['balance']))??0;await db.insert('wallets',{'name':name,'type':val(row,['type']).isEmpty?'Cash':val(row,['type']),'currency':val(row,['currency']).isEmpty?'PKR':val(row,['currency']).toUpperCase(),'balance':balance,'opening_balance':double.tryParse(val(row,['opening_balance']))??balance,'notes':val(row,['notes','memo']),'icon_code':Icons.account_balance_wallet_outlined.codePoint,'created_at':DateTime.now().toIso8601String()});count++;}
        _message('Imported $count wallet(s).');
      } else if(type=='Parties'){
        var count=0;for(final row in data.skip(1)){final name=val(row,['name','party']);if(name.isEmpty)continue;await PartyService.addParty(name:name,phone:val(row,['phone']),currency:val(row,['currency']).isEmpty?'PKR':val(row,['currency']),notes:val(row,['notes','memo']),email:val(row,['email']),city:val(row,['city']),address:val(row,['address']));count++;}_message('Imported $count party/parties.');
      } else if(type=='Categories'){
        var count=0;for(final row in data.skip(1)){final name=val(row,['name','category']),t=val(row,['type']).toLowerCase();if(name.isEmpty||(t!='income'&&t!='expense'))continue;final label=t=='income'?'Income':'Expense';final items=await CategoryService.getCategoryMaps(label);if(items.any((x)=>x['name'].toString().toLowerCase()==name.toLowerCase()))continue;items.add({'name':name,'icon':Icons.category_outlined.codePoint});await CategoryService.saveCategoryMaps(label,items);count++;}_message('Imported $count categor(y/ies).');
      } else {
        var count=0, skipped=0;final db=DatabaseManager.instance.database;
        for(final row in data.skip(1)){
          final recordType = val(row, ['_record_type']).toLowerCase();
          // All Records import mein master data pehle restore hota hai.
          if (type == 'All Records' && recordType == 'wallets') {
            final name = val(row, ['name']);
            if (name.isEmpty) { skipped++; continue; }
            final exists = await db.query('wallets', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
            if (exists.isEmpty) {
              await db.insert('wallets', {
                'name': name,
                'type': val(row, ['type']).isEmpty ? 'Cash' : val(row, ['type']),
                'currency': val(row, ['currency']).isEmpty ? 'PKR' : val(row, ['currency']).toUpperCase(),
                // Full restore opening balance se start hota hai; imported entries current balance rebuild karti hain.
                'balance': double.tryParse(val(row, ['opening_balance'])) ?? double.tryParse(val(row, ['balance'])) ?? 0,
                'opening_balance': double.tryParse(val(row, ['opening_balance'])) ?? double.tryParse(val(row, ['balance'])) ?? 0,
                'notes': val(row, ['notes']),
                'icon_code': int.tryParse(val(row, ['icon_code'])) ?? Icons.account_balance_wallet_outlined.codePoint,
                'created_at': val(row, ['created_at']).isEmpty ? DateTime.now().toIso8601String() : val(row, ['created_at']),
              });
              count++;
            }
            continue;
          }
          if (type == 'All Records' && recordType == 'parties') {
            final name = val(row, ['name']);
            if (name.isEmpty) { skipped++; continue; }
            final exists = await db.query('parties', columns: ['id'], where: 'LOWER(name)=LOWER(?)', whereArgs: [name], limit: 1);
            if (exists.isEmpty) {
              await PartyService.addParty(
                name: name,
                phone: val(row, ['phone']),
                currency: val(row, ['currency']).isEmpty ? 'PKR' : val(row, ['currency']),
                notes: val(row, ['notes']),
                email: val(row, ['email']),
                city: val(row, ['city']),
                address: val(row, ['address']),
              );
              count++;
            }
            continue;
          }
          if (type == 'All Records' && recordType == 'categories') {
            final name = val(row, ['name']);
            final categoryType = val(row, ['type']).toLowerCase();
            if (name.isNotEmpty && (categoryType == 'income' || categoryType == 'expense')) {
              final label = categoryType == 'income' ? 'Income' : 'Expense';
              final items = await CategoryService.getCategoryMaps(label);
              if (!items.any((x) => x['name'].toString().toLowerCase() == name.toLowerCase())) {
                items.add({'name': name, 'icon': int.tryParse(val(row, ['icon'])) ?? Icons.category_outlined.codePoint});
                await CategoryService.saveCategoryMaps(label, items);
                count++;
              }
            }
            continue;
          }
          final amount=double.tryParse(val(row,['amount','purchase price']));
          final date=DateTime.tryParse(val(row,['date','lending date','repayment date','purchase date']));
          if(amount==null||amount<=0||date==null||!_dateOk({'date':date.toIso8601String()})){skipped++;continue;}
          final raw=val(row,['type']).toLowerCase();
          final walletName=val(row,['wallet']);
          final selectedId=wallet=='All Wallets'?null:int.tryParse(wallet);
          final walletRows=selectedId==null
            ? await db.query('wallets',columns:['id','currency'],where:'LOWER(name)=LOWER(?)',whereArgs:[walletName],limit:1)
            : await db.query('wallets',columns:['id','currency'],where:'id=?',whereArgs:[selectedId],limit:1);
          final walletId=walletRows.isEmpty?0:(walletRows.first['id'] as num).toInt();
          final walletCurrency=(walletRows.isEmpty?'':walletRows.first['currency']?.toString()??'PKR').toUpperCase();
          try {
            if(raw=='income'||raw=='expense'||raw=='transfer'){
              final t=raw=='income'?'Income':raw=='expense'?'Expense':'Transfer';
              if((type!='All Records'&&type!=t)||walletId<=0){skipped++;continue;}
              final currency=val(row,['currency']).toUpperCase();
              if(currency.isNotEmpty&&currency!=walletCurrency)throw Exception('Currency mismatch');
              int? destinationId;
              if(t=='Transfer'){
                final destinationName=val(row,['destination wallet','to wallet','to_wallet']);
                final dest=await db.query('wallets',columns:['id','currency'],where:'LOWER(name)=LOWER(?)',whereArgs:[destinationName],limit:1);
                if(dest.isEmpty)throw Exception('Destination wallet missing');
                destinationId=(dest.first['id'] as num).toInt();
                if((val(row,['destination currency']).isNotEmpty)&&val(row,['destination currency']).toUpperCase()!=dest.first['currency'].toString().toUpperCase())throw Exception('Destination currency mismatch');
              }
              await db.transaction((txn) async => TransactionsService.createModuleLedgerEntry(txn,type:t,amount:amount,walletId:walletId,toWalletId:destinationId,category:val(row,['category']),note:val(row,['memo','notes']),date:date.toIso8601String()));
              count++;
            } else if(raw=='loan given'||raw=='loan taken'||raw=='given'||raw=='taken'||type=='Loan Given'||type=='Loan Taken'){
              final loanType=(raw.contains('taken')||type=='Loan Taken')?'taken':'given';
              if(type!='All Records'&&type!=(loanType=='given'?'Loan Given':'Loan Taken')){skipped++;continue;}
              final partyName=val(row,['party','party name']);
              final parties=await db.query('parties',columns:['id','currency'],where:'LOWER(name)=LOWER(?)',whereArgs:[partyName],limit:1);
              if(parties.isEmpty||partyName.isEmpty)throw Exception('Party missing');
              final currency=(val(row,['currency']).isEmpty?parties.first['currency'].toString():val(row,['currency'])).toUpperCase();
              if(currency!=parties.first['currency'].toString().toUpperCase())throw Exception('Party currency mismatch');
              final loan=LoansModel(partyId:(parties.first['id'] as num).toInt(),loanType:loanType,amount:amount,remainingAmount:amount,walletId:walletId,currency:currency,lendingDate:date.toIso8601String().split('T').first,dueDate:DateTime.tryParse(val(row,['due date']))?.toIso8601String().split('T').first,description:val(row,['description']),notes:val(row,['memo','notes']),createdAt:DateTime.now().toIso8601String());
              final newLoanId = await LoansService.addLoan(loan);
              final oldLoanId = int.tryParse(val(row, ['id']));
              if (oldLoanId != null) importedLoanIds[oldLoanId] = newLoanId;
              count++;
            } else if(raw=='loan increase'||raw=='increase'||raw=='interest'||type=='Loan Increase'){
              if(type!='All Records'&&type!='Loan Increase'){skipped++;continue;}
              final partyName=val(row,['party','party name']);
              final parties=await db.query('parties',columns:['id'],where:'LOWER(name)=LOWER(?)',whereArgs:[partyName],limit:1);
              if(parties.isEmpty)throw Exception('Party missing');
              final originalLoanId = int.tryParse(val(row, ['loan_id']));
              final mappedLoanId = originalLoanId == null ? null : importedLoanIds[originalLoanId];
              final loanRows = mappedLoanId != null
                  ? await db.query('loans', where: 'id = ?', whereArgs: [mappedLoanId], limit: 1)
                  : await db.query('loans', where: 'party_id=? AND loan_type=? AND COALESCE(source_type,\\'\\')=\\'\\'', whereArgs: [parties.first['id'], val(row,['loan type']).toLowerCase().contains('taken')?'taken':'given'], orderBy: 'id DESC', limit: 1);
              if(loanRows.isEmpty)throw Exception('Related loan missing');
              final action=raw=='interest'||val(row,['action type']).toLowerCase()=='interest'?'interest':'increase';
              await LoansService.addLoanAdjustment(loanId:(loanRows.first['id'] as num).toInt(),actionType:action,amount:amount,walletId:action=='interest'?0:walletId,actionDate:date.toIso8601String().split('T').first,notes:val(row,['memo','notes']));count++;
            } else if(raw=='loan repayment received'||raw=='loan repayment made'||type=='Loan Repayment Received'||type=='Loan Repayment Made'){
              final expectedGiven=raw.contains('received')||type=='Loan Repayment Received';
              if(type!='All Records'&&type!=(expectedGiven?'Loan Repayment Received':'Loan Repayment Made')){skipped++;continue;}
              final partyName=val(row,['party','party name']);
              final parties=await db.query('parties',columns:['id'],where:'LOWER(name)=LOWER(?)',whereArgs:[partyName],limit:1);
              if(parties.isEmpty||walletId<=0)throw Exception('Party or wallet missing');
              final originalLoanId = int.tryParse(val(row, ['loan_id']));
              final mappedLoanId = originalLoanId == null ? null : importedLoanIds[originalLoanId];
              final loanRows = mappedLoanId != null
                  ? await db.query('loans', where: 'id = ?', whereArgs: [mappedLoanId], limit: 1)
                  : await db.query('loans', where: 'party_id=? AND loan_type=? AND COALESCE(source_type,\\'\\')=\\'\\'', whereArgs: [parties.first['id'], expectedGiven?'given':'taken'], orderBy: 'id DESC');
              final matchingLoans = loanRows.where((x) => (x['remaining_amount'] as num).toDouble() >= amount).toList();
              if (matchingLoans.isEmpty) throw Exception('Open matching loan missing');
              final loanRow = matchingLoans.first;
              final savedWalletCurrency = val(row, ['wallet_currency']).isEmpty
                  ? walletCurrency
                  : val(row, ['wallet_currency']).toUpperCase();
              if (walletCurrency != savedWalletCurrency) {
                throw Exception('Repayment wallet currency does not match the exported record.');
              }
              final exportedWalletAmount = double.tryParse(val(row, ['wallet_amount']));
              final exportedRate = double.tryParse(val(row, ['exchange_rate']));
              await LoansService.addRepayment(RepaymentModel(
                loanId: (loanRow['id'] as num).toInt(),
                amount: amount,
                walletId: walletId,
                repaymentDate: date.toIso8601String().split('T').first,
                notes: val(row, ['memo','notes']),
                createdAt: DateTime.now().toIso8601String(),
                walletCurrency: walletCurrency,
                walletAmount: exportedWalletAmount ?? amount,
                exchangeRate: exportedRate ?? 1.0,
                isManualRate: exportedWalletAmount != null && exportedRate != null,
                rateSource: val(row, ['rate_source']).isEmpty ? 'Imported' : val(row, ['rate_source']),
                baseCurrencyAtTime: val(row, ['base_currency_at_time']).isEmpty ? 'PKR' : val(row, ['base_currency_at_time']),
                baseExchangeRate: double.tryParse(val(row, ['base_exchange_rate'])),
                baseConvertedAmount: double.tryParse(val(row, ['base_converted_amount'])),
                baseRateSource: val(row, ['base_rate_source']).isEmpty ? 'Imported' : val(row, ['base_rate_source']),
              ));
              count++;
            } else if(raw=='asset'||type=='Asset'){
              if(type!='All Records'&&type!='Asset'){skipped++;continue;}
              final paymentType = val(row, ['payment_type']).toLowerCase() == 'loan' ? 'Loan' : 'Wallet';
              int? assetPartyId;
              var assetCurrency = val(row, ['currency']).isEmpty ? walletCurrency : val(row, ['currency']).toUpperCase();
              var assetWalletId = walletId;
              if (paymentType == 'Loan') {
                final partyName = val(row, ['party', 'party name']);
                final partyRows = await db.query('parties', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [partyName], limit: 1);
                if (partyRows.isEmpty) throw Exception('Asset purchase party missing');
                assetPartyId = (partyRows.first['id'] as num).toInt();
                assetCurrency = partyRows.first['currency'].toString().toUpperCase();
                assetWalletId = 0;
              } else {
                if(assetWalletId<=0)throw Exception('Asset wallet missing');
                if(assetCurrency!=walletCurrency)throw Exception('Asset currency mismatch');
              }
              final asset=AssetsModel(
                name:val(row,['name','asset']),
                AssetType:val(row,['asset type','asset_type']).isEmpty?'Other':val(row,['asset type','asset_type']),
                purchasePrice:amount,
                currentValue:double.tryParse(val(row,['current value','value']))??amount,
                purchaseDate:date,
                walletId:assetWalletId,
                paymentType:paymentType,
                partyId:assetPartyId,
                currency:assetCurrency,
                description:val(row,['description']),
                notes:val(row,['memo','notes']),
                includeInConsolidatedBalance: val(row, ['include_in_consolidated_balance']) == '1',
                createdAt:DateTime.tryParse(val(row, ['created_at'])) ?? DateTime.now(),
              );
              final assetsService = AssetsService();
              final assetId = await assetsService.addAssetWithAttachments(asset,const []);
              if (val(row, ['is_sold']) == '1' || val(row, ['is_sold']).toLowerCase() == 'true') {
                final salePrice = double.tryParse(val(row, ['sale_price']));
                final saleDate = DateTime.tryParse(val(row, ['sale_date']));
                if (salePrice == null || saleDate == null) {
                  throw Exception('Sold asset is missing its sale amount or date.');
                }
                final saleIsLoan = val(row, ['sale_payment_type']).toLowerCase() == 'loan';
                int saleWalletId = 0;
                int? salePartyId;
                var saleWalletCurrency = val(row, ['sale_wallet_currency']).toUpperCase();
                if (saleIsLoan) {
                  final buyerName = val(row, ['sale party', 'sale_party']);
                  final buyer = await db.query('parties', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [buyerName], limit: 1);
                  if (buyer.isEmpty) throw Exception('Asset sale buyer party missing.');
                  salePartyId = (buyer.first['id'] as num).toInt();
                } else {
                  final saleWalletName = val(row, ['sale wallet', 'sale_wallet']);
                  final saleWalletRows = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [saleWalletName], limit: 1);
                  if (saleWalletRows.isEmpty) throw Exception('Asset sale wallet missing.');
                  saleWalletId = (saleWalletRows.first['id'] as num).toInt();
                  saleWalletCurrency = saleWalletRows.first['currency'].toString().toUpperCase();
                }
                await assetsService.sellAsset(
                  assetId: assetId,
                  salePrice: salePrice,
                  saleDate: saleDate,
                  saleWalletId: saleWalletId,
                  paymentType: saleIsLoan ? 'Loan' : 'Wallet',
                  partyId: salePartyId,
                  walletAmount: double.tryParse(val(row, ['sale_wallet_amount'])),
                  walletCurrency: saleWalletCurrency.isEmpty ? null : saleWalletCurrency,
                  exchangeRate: double.tryParse(val(row, ['sale_exchange_rate'])) ?? 1.0,
                  isManualRate: val(row, ['sale_is_manual_rate']) == '1',
                );
              }
              // Asset purchase/sale ke linked loan repayments bhi asset ke saath restore karein.
              final linkedRepaymentsRaw = val(row, ['linked_loan_repayments_json']);
              if (linkedRepaymentsRaw.isNotEmpty) {
                final savedRepayments = (jsonDecode(linkedRepaymentsRaw) as List)
                    .whereType<Map>()
                    .map((entry) => Map<String, dynamic>.from(entry));
                final savedAssetRows = await db.query('assets', columns: ['linked_loan_id', 'sale_linked_loan_id'], where: 'id = ?', whereArgs: [assetId], limit: 1);
                if (savedAssetRows.isNotEmpty) {
                  final savedAsset = savedAssetRows.first;
                  for (final repayment in savedRepayments) {
                    final originalLinkedLoanId = (repayment['original_loan_id'] as num?)?.toInt();
                    final currentLinkedLoanId = originalLinkedLoanId == null
                        ? null
                        : ((int.tryParse(val(row, ['linked_loan_id'])) == originalLinkedLoanId)
                            ? (savedAsset['linked_loan_id'] as num?)?.toInt()
                            : (savedAsset['sale_linked_loan_id'] as num?)?.toInt());
                    if (currentLinkedLoanId == null) throw Exception('Asset-linked repayment loan could not be mapped.');
                    final repaymentWalletName = repayment['wallet']?.toString() ?? '';
                    final repaymentWalletRows = await db.query('wallets', columns: ['id', 'currency'], where: 'LOWER(name)=LOWER(?)', whereArgs: [repaymentWalletName], limit: 1);
                    if (repaymentWalletRows.isEmpty) throw Exception('Asset-linked repayment wallet missing.');
                    final repaymentWalletId = (repaymentWalletRows.first['id'] as num).toInt();
                    final repaymentWalletCurrency = repaymentWalletRows.first['currency'].toString().toUpperCase();
                    final savedWalletCurrency = (repayment['wallet_currency']?.toString() ?? repaymentWalletCurrency).toUpperCase();
                    if (savedWalletCurrency != repaymentWalletCurrency) throw Exception('Asset-linked repayment wallet currency mismatch.');
                    final repaymentAmount = (repayment['amount'] as num).toDouble();
                    final walletAmount = (repayment['wallet_amount'] as num?)?.toDouble() ?? repaymentAmount;
                    final exchangeRate = (repayment['exchange_rate'] as num?)?.toDouble() ?? 1.0;
                    await LoansService.addRepayment(RepaymentModel(
                      loanId: currentLinkedLoanId,
                      amount: repaymentAmount,
                      walletId: repaymentWalletId,
                      repaymentDate: (repayment['repayment_date'] ?? '').toString(),
                      notes: (repayment['notes'] ?? '').toString(),
                      createdAt: (repayment['created_at'] ?? DateTime.now().toIso8601String()).toString(),
                      walletCurrency: repaymentWalletCurrency,
                      walletAmount: walletAmount,
                      exchangeRate: exchangeRate,
                      isManualRate: true,
                      rateSource: (repayment['rate_source'] ?? 'Imported').toString(),
                      baseCurrencyAtTime: (repayment['base_currency_at_time'] ?? 'PKR').toString(),
                      baseExchangeRate: (repayment['base_exchange_rate'] as num?)?.toDouble(),
                      baseConvertedAmount: (repayment['base_converted_amount'] as num?)?.toDouble(),
                      baseRateSource: (repayment['base_rate_source'] ?? 'Imported').toString(),
                    ));
                  }
                }
              }
              count++;
            } else {skipped++;}
          } catch(_){skipped++;}
        }
        _message('Imported $count record(s); $skipped row(s) skipped.');
      }
    } catch(e){_message('Import failed: $e');} finally{if(mounted)setState(()=>busy=false);}
  }
  void _message(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  Widget _select(String label,String value,List<DropdownMenuItem<String>> items,ValueChanged<String?> onChanged)=>Padding(padding:const EdgeInsets.only(bottom:12),child:DropdownButtonFormField<String>(value:value,isExpanded:true,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder()),items:items,onChanged:busy?null:onChanged));
  @override
  Widget build(BuildContext context){
    final walletItems=<DropdownMenuItem<String>>[const DropdownMenuItem(value:'All Wallets',child:Text('All Wallets')),...wallets.map((w)=>DropdownMenuItem(value:w['id'].toString(),child:Text('${w['name']} (${w['currency']??'PKR'})')))];
    final walletValue=walletItems.any((x)=>x.value==wallet)?wallet:'All Wallets';
    return Scaffold(appBar:AppBar(title:const Text('Import & Export')),body:ListView(padding:EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,16,AppPagePadding.defaultHorizontal,24),children:[
      _select('Type',type,types.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),(v)=>setState(()=>type=v??type)),
      _select('Wallet',walletValue,walletItems,(v)=>setState(()=>wallet=v??'All Wallets')),
      _select('Date Range',range,ranges.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),(v)async{if(v=='Custom Date Range'){final d=await showDateRangePicker(context:context,firstDate:DateTime(2000),lastDate:DateTime(2100),initialDateRange:customRange);if(d!=null)setState(() { customRange=d; range=v!; });}else{setState(()=>range=v??range);}}),
      _select('Format',format,const [DropdownMenuItem(value:'CSV',child:Text('CSV')),DropdownMenuItem(value:'Excel',child:Text('Excel (.xlsx)'))],(v)=>setState(()=>format=v??format)),
      const SizedBox(height:12),
      SizedBox(height:48,child:FilledButton.icon(onPressed:busy?null:_import,icon:const Icon(Icons.file_download_outlined),label:const Text('Import'))),
      const SizedBox(height:10),
      SizedBox(height:48,child:OutlinedButton.icon(onPressed:busy?null:_export,icon:const Icon(Icons.file_upload_outlined),label:const Text('Export'))),
    ]));
  }
}
