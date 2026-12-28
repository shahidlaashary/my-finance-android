import 'package:flutter/material.dart';
import 'package:my_finance/core/widgets/bottom_sheet.dart';
import 'package:my_finance/core/widgets/app_page_padding.dart';
import 'package:my_finance/core/services/app_refresh_service.dart';
import 'package:my_finance/core/localization/app_text.dart';
import 'package:my_finance/modules/stock/services/stock_service.dart';

/// Stock items, quantities aur low-stock status manage karne ki screen.
class StockManagerScreen extends StatefulWidget {
  const StockManagerScreen({super.key});
  @override State<StockManagerScreen> createState()=>_StockManagerScreenState();
}
class _StockManagerScreenState extends State<StockManagerScreen>{
  List<StockItem> _items=[]; bool _loading=true; bool _lowOnly=false; String _search='';
  @override void initState(){super.initState();AppRefreshController.revision.addListener(_onAppDataChanged);_load();}
  void _onAppDataChanged(){if(mounted)_load();}
  @override void dispose(){AppRefreshController.revision.removeListener(_onAppDataChanged);super.dispose();}
  /// Stock service se items aur current stock quantities load karta hai.
  Future<void> _load() async {try{final v=await StockService.getItems();if(mounted)setState(()=>_items=v);}catch(e){_msg('${tr('Unable to load stock:')} $e');}finally{if(mounted)setState(()=>_loading=false);}}
  String tr(String value) => appText(context, value, const {
    'Unable to load stock:': 'اسٹاک لوڈ نہیں ہو سکا:',
    'Stock item added.': 'اسٹاک آئٹم شامل کر دیا گیا۔',
    'Stock item updated.': 'اسٹاک آئٹم اپ ڈیٹ کر دیا گیا۔',
    'Stock In': 'اسٹاک میں اضافہ',
    'Stock Out': 'اسٹاک سے اخراج',
    'Available:': 'دستیاب:',
    'Quantity *': 'مقدار *',
    'Purchase Price per Unit': 'فی یونٹ خریداری قیمت',
    'Sale Price per Unit': 'فی یونٹ فروخت قیمت',
    'Cancel': 'منسوخ کریں',
    'Save': 'محفوظ کریں',
    'No stock movements yet.': 'ابھی اسٹاک کی کوئی نقل و حرکت درج نہیں۔',
    'Movement History': 'نقل و حرکت کی تاریخ',
    'No SKU': 'SKU موجود نہیں',
    'Alert at:': 'انتباہ کی حد:',
    'Could not save item:': 'آئٹم محفوظ نہیں ہو سکا:',
  }[value] ?? value);
  void _msg(String s){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(s)));}
  String _qty(double n)=>n==n.roundToDouble()?n.toStringAsFixed(0):n.toStringAsFixed(2);
  Future<void> _edit([StockItem? item]) async {
    final saved = await AppBottomSheet.show<bool>(
      context: context,
      useSharedSurface: true,
      builder: (_) => StockItemFormScreen(item: item),
      maxHeightFactor: .94,
      keyboardHeightFactor: .95,
      cornerRadius: 22,
    );
    if (saved == true && mounted) {
      await _load();
      _msg(item == null ? tr('Stock item added.') : tr('Stock item updated.'));
    }
  }

  Future<void> _movement(StockItem item,String type) async {
    final qty=TextEditingController(),price=TextEditingController(text:type=='IN'?item.purchasePrice.toString():item.salePrice.toString()),note=TextEditingController();
    DateTime date=DateTime.now();
    String fmt(DateTime d)=>'${d.year.toString().padLeft(4,'0')}-${d.month.toString().padLeft(2,'0')}-${d.day.toString().padLeft(2,'0')}';
    final ok=await showDialog<bool>(context:context,builder:(ctx)=>StatefulBuilder(builder:(ctx,setD)=>AlertDialog(
      title:Text(type=='IN'?'${tr('Stock In')} • ${item.name}':'${tr('Stock Out')} • ${item.name}'),
      content:SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,children:[
        Text('${tr('Available:')} ${_qty(item.quantity)} ${item.unit}'),
        TextField(controller:qty,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Quantity *')))),
        TextField(controller:price,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:AppBottomSheet.fieldDecoration(context, InputDecoration(labelText:type=='IN'?tr('Purchase Price per Unit'):tr('Sale Price per Unit')))),
        ListTile(contentPadding:EdgeInsets.zero,title:Text(tr('Date')),subtitle:Text(fmt(date)),trailing:const Icon(Icons.calendar_month),onTap:()async{final d=await showDatePicker(context:ctx,initialDate:date,firstDate:DateTime(2000),lastDate:DateTime(2100));if(d!=null)setD(()=>date=d);}),
        TextField(controller:note,decoration:AppBottomSheet.fieldDecoration(context, InputDecoration(labelText: tr('Note')))),
      ])),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:Text(appText(context, "Cancel", "منسوخ کریں"))),FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:Text(type=='IN'?tr('Add Stock'):tr('Remove Stock')))],
    )));
    if(ok==true){final q=double.tryParse(qty.text),p=double.tryParse(price.text);if(q==null||p==null||q<=0||p<0){_msg(tr('Enter a valid quantity and price.'));}else{try{await StockService.adjustStock(itemId:item.id!,type:type,quantity:q,unitPrice:p,date:fmt(date),note:note.text);await _load();_msg(type=='IN'?tr('Stock added.'):tr('Stock removed.'));}catch(e){_msg('${tr('Stock update failed:')} $e');}}}
    qty.dispose();price.dispose();note.dispose();
  }
  Future<void> _history(StockItem item) async {
    await showDialog<void>(context:context,builder:(ctx)=>Dialog(child:SizedBox(width:480,child:Padding(padding:const EdgeInsets.all(16),child:Column(mainAxisSize:MainAxisSize.min,children:[
      Row(children:[Expanded(child:Text('${item.name} • ${tr('Movement History')}',style:const TextStyle(fontSize:18,fontWeight:FontWeight.bold))),IconButton(onPressed:()=>Navigator.pop(ctx),icon:const Icon(Icons.close))]),
      Flexible(child:FutureBuilder<List<StockMovement>>(future:StockService.getMovements(item.id!),builder:(context,s){if(s.connectionState==ConnectionState.waiting)return const Center(child:CircularProgressIndicator());if(s.hasError)return Text('Error: ${s.error}');final rows=s.data??[];if(rows.isEmpty)return Padding(padding:EdgeInsets.all(20),child:Text(appText(context, 'No stock movements yet.', 'ابھی اسٹاک کی کوئی نقل و حرکت درج نہیں۔')));return ListView(shrinkWrap:true,children:rows.map((m)=>ListTile(leading:Icon(m.type=='IN'?Icons.south_west:Icons.north_east,color:m.type=='IN'?Theme.of(context).colorScheme.secondary:Theme.of(context).colorScheme.tertiary),title:Text('${m.type=='IN'?tr('Stock In'):tr('Stock Out')} • ${_qty(m.quantity)} ${item.unit}'),subtitle:Text('${m.date} • ${m.note}'),trailing:Text(m.unitPrice.toStringAsFixed(2)))).toList());})),
    ])))));
  }
  @override Widget build(BuildContext context){
    final query=_search.trim().toLowerCase();
    final visible=_items.where((i)=>(!_lowOnly||i.isLowStock)&&(query.isEmpty||i.name.toLowerCase().contains(query)||i.sku.toLowerCase().contains(query)||i.category.toLowerCase().contains(query))).toList();
    final lowCount=_items.where((i)=>i.isLowStock).length;
    return Scaffold(appBar:AppBar(title:Text(tr('Stock Manager'),style:TextStyle(fontWeight:FontWeight.w800)),actions:[IconButton(tooltip:tr('Add stock item'),onPressed:()=>_edit(),icon:const Icon(Icons.add_box_outlined)),IconButton(onPressed:_load,icon:const Icon(Icons.refresh))]),
      body:_loading?const Center(child:CircularProgressIndicator()):RefreshIndicator(onRefresh:_load,child:ListView(padding:const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal,12,AppPagePadding.defaultHorizontal,100),children:[
        Row(children:[Expanded(child:_summary(tr('Total Items'),'${_items.length}',Icons.inventory_2_outlined)),const SizedBox(width: AppBottomSheet.fieldHorizontalGap),Expanded(child:_summary(tr('Low Stock'),'$lowCount',Icons.warning_amber_rounded,color:lowCount>0?Theme.of(context).colorScheme.tertiary:null))]),
        const SizedBox(height: AppBottomSheet.fieldVerticalGap),
        TextField(onChanged:(v)=>setState(()=>_search=v),decoration:AppBottomSheet.fieldDecoration(context, InputDecoration(prefixIcon:Icon(Icons.search),hintText: tr('Search item, SKU or category'),))),
        const SizedBox(height: AppBottomSheet.fieldVerticalGap),
        SwitchListTile(contentPadding:const EdgeInsets.symmetric(horizontal:12),shape:RoundedRectangleBorder(borderRadius:BorderRadius.circular(14)),tileColor:Theme.of(context).colorScheme.surfaceContainerHighest.withValues(alpha:.45),title:Text(tr('Show low-stock items only')),value:_lowOnly,onChanged:(v)=>setState(()=>_lowOnly=v)),
        const SizedBox(height:8),
        if(visible.isEmpty)Padding(padding:const EdgeInsets.all(28),child:Center(child:Text(_items.isEmpty?tr('No stock items yet. Add your first item.'):query.isNotEmpty?tr('No matching stock items.'):_lowOnly?tr('No low-stock items. Everything is above its alert level.'):tr('No stock items to show.')))),
        ...visible.map((i)=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Row(children:[Expanded(child:Text(i.name,style:const TextStyle(fontSize:16,fontWeight:FontWeight.w800))),if(i.isLowStock)Chip(label:Text(tr('Low Stock')),backgroundColor:Theme.of(context).colorScheme.tertiaryContainer)]),
          Text('${i.category} • ${i.sku.isEmpty?'No SKU':i.sku}'),
          const SizedBox(height:8),
          Row(mainAxisAlignment:MainAxisAlignment.spaceBetween,children:[Text('${tr('Available:')} ${_qty(i.quantity)} ${i.unit}',style:const TextStyle(fontWeight:FontWeight.w700)),Text('${tr('Alert at:')} ${_qty(i.lowStockAt)} ${i.unit}')]),
          if(i.lowStockAt>0)Padding(padding:const EdgeInsets.only(top:6),child:LinearProgressIndicator(value:(i.quantity/i.lowStockAt).clamp(0,1).toDouble(),color:i.isLowStock?Theme.of(context).colorScheme.tertiary:null)),
          Wrap(spacing:2,children:[
            TextButton.icon(onPressed:()=>_movement(i,'IN'),icon:const Icon(Icons.add_circle_outline),label:Text(tr('Stock In'))),
            TextButton.icon(onPressed:()=>_movement(i,'OUT'),icon:const Icon(Icons.remove_circle_outline),label:Text(tr('Stock Out'))),
            IconButton(tooltip:tr('History'),onPressed:()=>_history(i),icon:const Icon(Icons.history)),
            IconButton(tooltip:tr('Edit'),onPressed:()=>_edit(i),icon:const Icon(Icons.edit_outlined)),
            IconButton(tooltip:tr('Delete'),onPressed:()async{final ok=await showDialog<bool>(context:context,builder:(c)=>AlertDialog(title:Text(tr('Delete item?')),content:Text(tr('This also deletes its stock movement history.')),actions:[TextButton(onPressed:()=>Navigator.pop(c,false),child:Text(appText(context, "Cancel", "Cancel"))),FilledButton(onPressed:()=>Navigator.pop(c,true),child:Text(appText(context, "Delete", "حذف کریں")))]));if(ok==true){await StockService.deleteItem(i.id!);await _load();}},icon:Icon(Icons.delete_outline,color:Theme.of(context).colorScheme.error)),
          ]),
        ])))),
      ])));
  }
  Widget _summary(String title,String value,IconData icon,{Color? color})=>Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Icon(icon,color:color??Theme.of(context).colorScheme.primary),const SizedBox(height:8),Text(value,style:const TextStyle(fontSize:23,fontWeight:FontWeight.w800)),Text(title,style:Theme.of(context).textTheme.bodySmall)])));
}

/// Creates or edits a stock item, including its opening quantity and pricing details.
class StockItemFormScreen extends StatefulWidget {
  final StockItem? item;

  const StockItemFormScreen({super.key, this.item});

  @override
  State<StockItemFormScreen> createState() => _StockItemFormScreenState();
}

class _StockItemFormScreenState extends State<StockItemFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _sku;
  late final TextEditingController _category;
  late final TextEditingController _unit;
  late final TextEditingController _quantity;
  late final TextEditingController _lowStock;
  late final TextEditingController _purchasePrice;
  late final TextEditingController _salePrice;
  late final TextEditingController _notes;
  bool _saving = false;

  bool get _isEditing => widget.item != null;

  String tr(String value) => appText(context, value, value);

  @override
  void initState() {
    super.initState();
    final item = widget.item;
    _name = TextEditingController(text: item?.name ?? '');
    _sku = TextEditingController(text: item?.sku ?? '');
    _category = TextEditingController(text: item?.category ?? 'General');
    _unit = TextEditingController(text: item?.unit ?? 'pcs');
    _quantity = TextEditingController(text: item?.quantity.toString() ?? '0');
    _lowStock = TextEditingController(text: item?.lowStockAt.toString() ?? '0');
    _purchasePrice = TextEditingController(text: item?.purchasePrice.toString() ?? '0');
    _salePrice = TextEditingController(text: item?.salePrice.toString() ?? '0');
    _notes = TextEditingController(text: item?.notes ?? '');
  }

  @override
  void dispose() {
    for (final controller in [
      _name, _sku, _category, _unit, _quantity, _lowStock,
      _purchasePrice, _salePrice, _notes,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  InputDecoration _decoration(String label, IconData icon, {String? helper, bool multiline = false}) {
    return AppBottomSheet.fieldDecoration(context, InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon),
      helperText: helper,
    ), multiline: multiline);
  }

  String? _requiredName(String? value) {
    if (value == null || value.trim().isEmpty) return tr('Item name is required.');
    return null;
  }

  String? _nonNegativeNumber(String? value, {bool mustBePositive = false}) {
    final number = double.tryParse(value?.trim() ?? '');
    if (number == null || !number.isFinite ||
        (mustBePositive ? number <= 0 : number < 0)) {
      return mustBePositive ? tr('Enter a quantity greater than zero.') : tr('Enter a valid number (0 or more).');
    }
    return null;
  }

  Widget _numberField(
    TextEditingController controller,
    String label,
    IconData icon, {
    bool enabled = true,
    String? helper,
  }) {
    return TextFormField(
      controller: controller,
      enabled: enabled,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      textInputAction: TextInputAction.next,
      decoration: _decoration(label, icon, helper: helper),
      validator: (value) => _nonNegativeNumber(value),
    );
  }

  Future<void> _save() async {
    if (_saving || !_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      final original = widget.item;
      await StockService.saveItem(
        StockItem(
          id: original?.id,
          name: _name.text.trim(),
          sku: _sku.text.trim(),
          category: _category.text.trim(),
          unit: _unit.text.trim(),
          // Existing quantity is intentionally immutable here. All changes
          // must go through Stock In / Stock Out to retain movement history.
          quantity: original?.quantity ?? double.parse(_quantity.text.trim()),
          lowStockAt: double.parse(_lowStock.text.trim()),
          purchasePrice: double.parse(_purchasePrice.text.trim()),
          salePrice: double.parse(_salePrice.text.trim()),
          notes: _notes.text.trim(),
        ),
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${tr('Could not save item:')} $error')),
      );
      setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(56),
        child: Material(
          color: theme.colorScheme.surface,
          child: AppBottomSheet.header(
            title: _isEditing ? tr('Edit Stock Item') : tr('Add Stock Item'),
            onClose: () => Navigator.of(context).pop(false),
            height: 56,
          ),
        ),
      ),
      body: Form(
        key: _formKey,
        child: SingleChildScrollView(
          primary: false,
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(AppPagePadding.defaultHorizontal, 8, AppPagePadding.defaultHorizontal, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? tr('Update item details') : tr('Enter the details of your inventory item'),
                style: theme.textTheme.bodyMedium?.copyWith(color: theme.hintColor),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _name,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.next,
                decoration: _decoration(tr('Item Name *'), Icons.inventory_2_outlined),
                validator: _requiredName,
              ),
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _sku,
                      textInputAction: TextInputAction.next,
                      decoration: _decoration(tr('SKU / Barcode'), Icons.qr_code_2_rounded),
                    ),
                  ),
                  const SizedBox(width: AppBottomSheet.fieldHorizontalGap),
                  Expanded(
                    child: TextFormField(
                      controller: _category,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: _decoration(tr('Category'), Icons.category_outlined),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _unit,
                      textCapitalization: TextCapitalization.words,
                      textInputAction: TextInputAction.next,
                      decoration: _decoration(tr('Unit'), Icons.straighten_rounded),
                    ),
                  ),
                  const SizedBox(width: AppBottomSheet.fieldHorizontalGap),
                  Expanded(
                    child: _numberField(
                      _quantity,
                      _isEditing ? tr('Current Quantity') : tr('Opening Quantity'),
                      Icons.numbers_rounded,
                      enabled: !_isEditing,
                      helper: _isEditing ? tr('Change via Stock In / Out') : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
              Row(
                children: [
                  Expanded(
                    child: _numberField(
                      _lowStock,
                      tr('Low Stock Alert At'),
                      Icons.warning_amber_rounded,
                    ),
                  ),
                  const SizedBox(width: AppBottomSheet.fieldHorizontalGap),
                  Expanded(
                    child: _numberField(
                      _purchasePrice,
                      tr('Purchase Price / Unit'),
                      Icons.shopping_cart_outlined,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
              _numberField(
                _salePrice,
                tr('Sale Price per Unit'),
                Icons.sell_outlined,
              ),
              const SizedBox(height: AppBottomSheet.fieldVerticalGap),
              TextFormField(
                controller: _notes,
                textCapitalization: TextCapitalization.sentences,
                minLines: 2,
                maxLines: 4,
                decoration: _decoration(tr('Notes (Optional)'), Icons.notes_rounded, multiline: true),
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEditing ? tr('Save Changes') : tr('Add Stock Item')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
