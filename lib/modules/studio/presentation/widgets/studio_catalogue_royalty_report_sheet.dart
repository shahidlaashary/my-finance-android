import 'package:flutter/material.dart';

class StudioCatalogueRoyaltyReportSheet extends StatefulWidget {
  const StudioCatalogueRoyaltyReportSheet({super.key, required this.records});
  final List<Map<String,Object?>> records;
  @override
  State<StudioCatalogueRoyaltyReportSheet> createState()=>_StudioCatalogueRoyaltyReportSheetState();
}

class _StudioCatalogueRoyaltyReportSheetState extends State<StudioCatalogueRoyaltyReportSheet>{
  String status='All', asset='All', period='All time', currency='All', payee='All', metric='Net';
  String? selectedMonth;
  double amount(Map<String,Object?> r,String k)=>(r[k] as num?)?.toDouble()??0;
  DateTime? date(Map<String,Object?> r){
    for(final k in ['period_end','created_at','paid_at']){
      final v=r[k]?.toString(); if(v!=null&&v.isNotEmpty){final d=DateTime.tryParse(v);if(d!=null)return d;}
    } return null;
  }
  List<Map<String,Object?>> get rows{
    final now=DateTime.now();
    final cutoff=period=='30 days'?now.subtract(const Duration(days:30)):period=='90 days'?now.subtract(const Duration(days:90)):period=='12 months'?DateTime(now.year-1,now.month,now.day):null;
    return widget.records.where((r){
      if(status!='All'&&r['status']?.toString().toLowerCase()!=status.toLowerCase())return false;
      if(asset!='All'&&r['asset_type']?.toString().toLowerCase()!=asset.toLowerCase())return false;
      if(currency!='All'&&r['currency_code']?.toString().toUpperCase()!=currency)return false;
      if(payee!='All'&&r['payee_name']?.toString()!=payee)return false;
      if(cutoff!=null){final d=date(r);if(d==null||d.isBefore(cutoff))return false;}
      return true;
    }).toList();
  }
  String fmt(double n)=>n.toStringAsFixed(2);
  Widget _bar(double height,Color color,bool selected)=>Container(height:height.clamp(1.0,115.0),width:5,decoration:BoxDecoration(color:color.withOpacity(selected?1:.72),borderRadius:BorderRadius.circular(3)));
  Widget _legend(Color color,String label)=>Row(mainAxisSize:MainAxisSize.min,children:[Container(width:9,height:9,decoration:BoxDecoration(color:color,borderRadius:BorderRadius.circular(2))),const SizedBox(width:4),Text(label,style:Theme.of(context).textTheme.labelSmall)]);
  Widget dropdown(String label,String value,List<String> options,ValueChanged<String?> change)=>DropdownButtonFormField<String>(
    value:value,isExpanded:true,decoration:InputDecoration(labelText:label,border:const OutlineInputBorder(),isDense:true),
    items:options.map((v)=>DropdownMenuItem(value:v,child:Text(v))).toList(),onChanged:change);
  @override
  Widget build(BuildContext context){
    final assetOptions=widget.records.map((r)=>r['asset_type']?.toString()??'').where((v)=>v.isNotEmpty).toSet().toList()..sort();
    final currencyOptions=widget.records.map((r)=>r['currency_code']?.toString().toUpperCase()??'').where((v)=>v.isNotEmpty).toSet().toList()..sort();
    final payeeOptions=widget.records.map((r)=>r['payee_name']?.toString()??'').where((v)=>v.isNotEmpty).toSet().toList()..sort();
    final totals=<String,Map<String,Object>>{}, payees=<String,Map<String,Object>>{};
    for(final r in rows){
      final cur=r['currency_code']?.toString().toUpperCase()??'???';
      final t=totals.putIfAbsent(cur,()=>{'count':0,'gross':0.0,'ded':0.0,'net':0.0});
      t['count']=(t['count'] as int)+1;t['gross']=(t['gross'] as double)+amount(r,'gross_amount');t['ded']=(t['ded'] as double)+amount(r,'deductions');t['net']=(t['net'] as double)+amount(r,'net_amount');
      final key='${r['payee_name']??'Unknown'} • $cur';
      final p=payees.putIfAbsent(key,()=>{'count':0,'gross':0.0,'ded':0.0,'net':0.0});
      p['count']=(p['count'] as int)+1;p['gross']=(p['gross'] as double)+amount(r,'gross_amount');p['ded']=(p['ded'] as double)+amount(r,'deductions');p['net']=(p['net'] as double)+amount(r,'net_amount');
    }
    final monthData=<String,double>{};final now=DateTime.now();
    for(int i=11;i>=0;i--){final d=DateTime(now.year,now.month-i,1);monthData['${d.year}-${d.month.toString().padLeft(2,'0')}']=0;}
    if(currency!='All'||currencyOptions.length<=1){
      for(final r in rows){final cur=r['currency_code']?.toString().toUpperCase();if(currency!='All'&&cur!=currency)continue;final d=date(r);if(d==null)continue;final key='${d.year}-${d.month.toString().padLeft(2,'0')}';if(!monthData.containsKey(key))continue;final k=metric=='Gross'?'gross_amount':metric=='Deductions'?'deductions':'net_amount';monthData[key]=monthData[key]!+amount(r,k);}
    }
    final max=monthData.values.fold<double>(0,(a,b)=>b>a?b:a);
    final chartMax=monthData.keys.fold<double>(0,(best,key){final rs=rows.where((r){final d=date(r);return d!=null&&'${d.year}-${d.month.toString().padLeft(2,'0')}'==key&&(currency=='All'||r['currency_code']?.toString().toUpperCase()==currency);});double total(String k)=>rs.fold<double>(0,(s,r)=>s+amount(r,k));final m=[total('gross_amount'),total('deductions'),total('net_amount')].reduce((a,b)=>a>b?a:b);return m>best?m:best;});
    final payeeEntries=payees.entries.toList()..sort((a,b)=>(b.value['net'] as double).compareTo(a.value['net'] as double));
    final chartRows=rows.where((r){final d=date(r);if(d==null)return false;final key='${d.year}-${d.month.toString().padLeft(2,'0')}';return selectedMonth==null||key==selectedMonth;}).toList();
    final drillRows=chartRows.where((r)=>currency=='All'||r['currency_code']?.toString().toUpperCase()==currency).toList();
    final metricKey=metric=='Gross'?'gross_amount':metric=='Deductions'?'deductions':'net_amount';
    return SafeArea(child:SizedBox(height:MediaQuery.of(context).size.height*.90,child:Column(children:[
      Padding(padding:const EdgeInsets.fromLTRB(18,8,8,8),child:Row(children:[Expanded(child:Text('Royalty Reports',style:Theme.of(context).textTheme.titleLarge)),IconButton(onPressed:()=>Navigator.pop(context),icon:const Icon(Icons.close))])),
      const Divider(height:1),
      Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
        Text('Filters',style:Theme.of(context).textTheme.titleMedium),const SizedBox(height:10),
        Row(children:[Expanded(child:dropdown('Status',status,['All','Pending','Approved','Paid','Disputed'],(v)=>setState(()=>status=v??'All'))),const SizedBox(width:8),Expanded(child:dropdown('Asset',asset,['All',...assetOptions],(v)=>setState(()=>asset=v??'All')))]),
        const SizedBox(height:8),
        Row(children:[Expanded(child:dropdown('Period',period,['All time','30 days','90 days','12 months'],(v)=>setState(()=>period=v??'All time'))),const SizedBox(width:8),Expanded(child:dropdown('Currency',currency,['All',...currencyOptions],(v)=>setState(()=>currency=v??'All')))]),
                Row(children:[Expanded(child:dropdown('Payee',payee,['All',...payeeOptions],(v)=>setState(()=>payee=v??'All'))),const SizedBox(width:8),Expanded(child:Align(alignment:Alignment.centerRight,child:TextButton.icon(onPressed:()=>setState(() { status='All'; asset='All'; period='All time'; currency='All'; payee='All'; metric='Net'; selectedMonth=null; }),icon:const Icon(Icons.filter_alt_off),label:const Text('Reset filters'))))]),
        const SizedBox(height:18),Text('Totals by currency',style:Theme.of(context).textTheme.titleMedium),
        if(totals.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(14),child:Text('No royalty records match these filters.')))
        else ...totals.entries.map((e)=>Card(child:Padding(padding:const EdgeInsets.all(12),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text('${e.key} • ${e.value['count']} records'),const SizedBox(height:6),Text('Gross: ${fmt(e.value['gross'] as double)}'),Text('Deductions: ${fmt(e.value['ded'] as double)}'),Text('Net: ${fmt(e.value['net'] as double)}',style:Theme.of(context).textTheme.titleMedium)])))),
        const SizedBox(height:18),Text('Monthly comparison',style:Theme.of(context).textTheme.titleMedium),const SizedBox(height:4),const Text('Compare gross, deductions and net. Tap a month to inspect its records.'),const SizedBox(height:8),
        Row(children:[Expanded(child:dropdown('Highlight metric',metric,['Gross','Deductions','Net'],(v)=>setState(()=>metric=v??'Net'))),IconButton(tooltip:'Clear month selection',onPressed:selectedMonth==null?null:()=>setState(()=>selectedMonth=null),icon:const Icon(Icons.clear))]),
         Card(
           child: Padding(
             padding: const EdgeInsets.all(10),
             child: SizedBox(
               height: 205,
               child: (currency == 'All' && currencyOptions.length > 1)
                   ? const Center(child: Text('Select a currency above to compare values separately.'))
                   : chartMax <= 0
                       ? const Center(child: Text('No graph data for these filters.'))
                       : Row(
                           crossAxisAlignment: CrossAxisAlignment.end,
                           children: monthData.entries.map((entry) {
                             final monthRows = rows.where((record) {
                               final d = date(record);
                               final key = d == null
                                   ? ''
                                   : '${d.year}-${d.month.toString().padLeft(2, '0')}';
                               return key == entry.key &&
                                   (currency == 'All' ||
                                       record['currency_code']?.toString().toUpperCase() == currency);
                             }).toList();
                             double sum(String key) => monthRows.fold<double>(
                                   0,
                                   (total, record) => total + amount(record, key),
                                 );
                             final gross = sum('gross_amount');
                             final deductions = sum('deductions');
                             final net = sum('net_amount');
                             final scale = chartMax > 0 ? 115 / chartMax : 0.0;
                             final selected = selectedMonth == entry.key;
                             return Expanded(
                               child: InkWell(
                                 onTap: () => setState(() {
                                   selectedMonth = selected ? null : entry.key;
                                 }),
                                 child: Padding(
                                   padding: const EdgeInsets.symmetric(horizontal: 2),
                                   child: Column(
                                     mainAxisAlignment: MainAxisAlignment.end,
                                     children: [
                                       Row(
                                         crossAxisAlignment: CrossAxisAlignment.end,
                                         mainAxisAlignment: MainAxisAlignment.center,
                                         children: [
                                           _bar(gross * scale, Theme.of(context).colorScheme.primary, selected),
                                           const SizedBox(width: 2),
                                           _bar(deductions * scale, Theme.of(context).colorScheme.tertiary, selected),
                                           const SizedBox(width: 2),
                                           _bar(net * scale, Theme.of(context).colorScheme.secondary, selected),
                                         ],
                                       ),
                                       const SizedBox(height: 5),
                                       Text(
                                         entry.key.substring(5),
                                         style: Theme.of(context).textTheme.labelSmall?.copyWith(
                                           fontWeight: selected ? FontWeight.bold : null,
                                         ),
                                       ),
                                     ],
                                   ),
                                 ),
                               ),
                             );
                           }).toList(),
                         ),
             ),
           ),
         ),
        const SizedBox(height:6),Wrap(spacing:12,children:[_legend(Theme.of(context).colorScheme.primary,'Gross'),_legend(Theme.of(context).colorScheme.tertiary,'Deductions'),_legend(Theme.of(context).colorScheme.secondary,'Net')]),
        if(selectedMonth!=null)...[const SizedBox(height:12),Text('Records for $selectedMonth',style:Theme.of(context).textTheme.titleSmall),if(drillRows.isEmpty)const Text('No records for this month.') else ...drillRows.map((r)=>Card(child:ListTile(title:Text(r['payee_name']?.toString()??'Unknown payee'),subtitle:Text('${r['asset_type']??'Asset'} • ${r['status']??'Unknown status'}'),trailing:Column(mainAxisAlignment:MainAxisAlignment.center,crossAxisAlignment:CrossAxisAlignment.end,children:[Text('${fmt(amount(r,metricKey))} ${r['currency_code']??''}'),Text(metric,style:Theme.of(context).textTheme.labelSmall)]))))],
        const SizedBox(height:18),Text('Payee breakdown',style:Theme.of(context).textTheme.titleMedium),
        if(payeeEntries.isEmpty)const Text('No payee data.')
        else ...payeeEntries.map((e){final name=e.key.split(' • ').first;final cur=e.key.split(' • ').last;return Card(child:ListTile(onTap:(){setState(() { payee=name; currency=cur; selectedMonth=null; });},title:Text(e.key),subtitle:Text('${e.value['count']} records • Gross ${fmt(e.value['gross'] as double)} • Deductions ${fmt(e.value['ded'] as double)}'),trailing:Row(mainAxisSize:MainAxisSize.min,children:[Text('${fmt(e.value['net'] as double)} Net'),const SizedBox(width:4),const Icon(Icons.chevron_right,size:18)])));}),
      ])),
    ]))));
  }
}
