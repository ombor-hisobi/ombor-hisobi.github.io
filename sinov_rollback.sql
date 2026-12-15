-- Yangi imkoniyatlar sinovi: oxirida ataylab xato beradi, shuning uchun bazada hech narsa qolmaydi.
do $$ declare n1 bigint; n2 bigint; nr bigint; e1 text; st numeric; av numeric; o text; c0 int; c1 int; d text := (now() at time zone 'Asia/Tashkent')::date::text; s jsonb;
begin
  select count(*) into c0 from sales;
  insert into items(id,name,unit,min,code) values('zz1','SINOV TOVAR','dona',0,'zz-1');
  insert into moves(id,item,type,qty,price,eq,eu,ep) values('zzm','zz1','in',10,1000,10,'dona',1000);
  s := jsonb_build_object('id','zzs1','date',d,'ts',now(),'customer','Sinov','lines','[{"item":"zz1","name":"SINOV TOVAR","eq":4,"eu":"dona","ep":1500,"sum":6000,"cost":4000}]'::jsonb,'total',6000,'paid',5000,'pay','naqd','pays','{"naqd":3000,"karta":2000,"otkazma":0}'::jsonb);
  n1 := ombor_sotuv(s,'[{"id":"zzo1","item":"zz1","qty":4,"price":1500,"eq":4,"eu":"dona","ep":1500}]');
  n2 := ombor_sotuv(s,'[{"id":"zzo1","item":"zz1","qty":4,"price":1500,"eq":4,"eu":"dona","ep":1500}]');
  s := jsonb_build_object('id','zzr1','date',d,'ts',now(),'customer','Sinov','kind','return','ref','zzs1','lines','[{"li":0,"item":"zz1","name":"SINOV TOVAR","eq":-3,"eu":"dona","ep":1500,"sum":-4500,"cost":-3000}]'::jsonb,'total',-4500,'paid',-3500,'pay','naqd');
  nr := ombor_sotuv(s,'[{"id":"zzo2","item":"zz1","qty":-3,"price":1500,"eq":-3,"eu":"dona","ep":1500}]');
  begin
    perform ombor_sotuv(s||'{"id":"zzr2"}','[{"id":"zzo3","item":"zz1","qty":-3,"price":1500,"eq":-3,"eu":"dona","ep":1500}]'); e1 := 'XATO: ortiqcha qaytdi';
  exception when others then e1 := sqlerrm; end;
  insert into expenses(id,cat,amount,date) values('zze','Svet',700,d::date);
  insert into suppliers(id,name) values('zzu','Sinov diler');
  insert into supplier_ops(id,supplier,type,amount,date,move) values('zzg','zzu','goods',10000,d::date,'zzm'),('zzp','zzu','pay',400,d::date,null);
  select lft, ombor_stat.av into st, av from ombor_stat where id='zz1';
  select count(*) into c1 from sales;
  o := ombor_tg_evening();
  raise exception 'SINOV | bir xil raqam: % | yangi cheklar: % | qaytarish: % | ortiqcha: % | qoldiq 9: % | kelish narxi 1000: % | %', n1=n2, c1-c0, nr>n1, e1, st, av, left(o,700);
end $$;
