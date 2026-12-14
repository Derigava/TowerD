import fs from 'node:fs';
const vows=[
['loyalty','Обет верности','Одна фракция на весь поход.','M14 51V10L49 15 41 25 49 35 14 30M7 52H22'],
['scarcity','Скудость','На 30% меньше материи в начале боя.','M25 21L19 9 32 13 45 9 39 21Q66 53 32 53Q-2 53 25 21M21 21H43M25 38H39'],
['irrevocable','Неотвратимость','Нельзя продавать башни.','M18 27V21A14 14 0 0 1 46 21V27M12 27H52V53H12ZM32 38V43'],
['solitude','Одиночество','По одной башне каждого вида.','M12 53H52M21 51L24 27 17 21V10H25V16H39V10H47V21L40 27 43 51M25 28H39M32 38V45'],
['silence','Безмолвие','Древо не призывает корни.','M31 13V31L16 39 10 51M31 31L46 38 54 48M31 31V54M31 23L43 15M10 10L54 54'],
['fragility','Хрупкость','Одна жизнь на весь поход.','M32 53Q1 32 10 17Q18 5 32 17Q46 5 54 17Q63 32 32 53ZM32 17L26 29 38 30 31 41'],
['haste','Нетерпение','Волны идут автоматически.','M13 10H51M13 54H51M19 11Q19 24 32 32Q45 39 45 53M45 11Q45 24 32 32Q19 39 19 53M23 19H41M24 47L32 42 40 47'],
['isolation','Разобщение','Нельзя подключать модификаторы.','M26 31L20 37A9 9 0 0 1 7 24L18 13Q25 7 32 13M38 33L44 27A9 9 0 0 1 57 40L46 51Q39 57 32 51M43 7L37 20M27 44L21 57'],
['oblivion','Забвение','Нельзя улучшать дальность.','M9 33Q32 3 55 33Q32 63 9 33ZM24 32A8 8 0 1 0 40 32A8 8 0 1 0 24 32M10 54L54 10']
];
const supplies=[
['last_argument','Последний довод','При продаже башня даёт последний залп. Чем больше вложено, тем сильнее удар.',['irrevocable']],
['time_tear','Слеза времени','Верни бой на 15 секунд назад. Постройки и улучшения останутся.',[]],
['second_tree','Семя второго Древа','Посади на дороге второе Древо. Оно ненадолго задержит врагов.',[]],
['giant_ashes','Пепел великана','Собери врагов одной волны в единого великана.',[]],
['twin_coin','Монета с двумя орлами','Случайная башня исчезнет. Расставь три её полные копии.',['solitude']]
];
const factions=[['legion','Легион','turret'],['nature','Природа','roots'],['cult','Культ','tentacles'],['elements','Элементалисты','fire'],['alchemy','Алхимики','poison'],['chrono','Хроно','portal']];
const catalog={version:1,vows:vows.map(([id,title,desc])=>({id,title,desc})),supplies:supplies.map(([id,title,desc,exclude])=>({id,title,desc,exclude,uses:1})),factions,legend:{id:'blind_mirror',title:'Зеркало слепого бога',lore:'В нём отражается то, чего никогда не существовало.',desc:'Проведи ось на поле. Отражения башен участвуют в связях и комбо, но сами не стреляют.',requires:vows.map(x=>x[0])}};
fs.writeFileSync('data/catalog.json',JSON.stringify(catalog,null,2)+'\n');
fs.writeFileSync('preview/catalog.js','const C = '+JSON.stringify(catalog)+';\n');
function svg(name,path,color='#e7c484',fill='none',w=4){
fs.writeFileSync('assets/'+name+'.svg',`<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 64 64"><path d="${path}" fill="${fill}" stroke="${color}" stroke-width="${w}" stroke-linecap="round" stroke-linejoin="round"/></svg>\n`)}
for(const [id,,,p] of vows)svg('vows/'+id,p);
svg('vows/won','M32 3L56 15V36Q52 50 32 61Q12 50 8 36V15ZM19 31L29 41 46 21','#ffdb80','#543715',5);
svg('vows/chosen','M32 3L57 16V48L32 61 7 48V16ZM20 33L32 17 44 33 32 47Z','#ffcc91','#912f1e',4);
svg('route/battle','M10 53L49 8 55 9 54 17 16 55M11 32L31 51M10 9L18 10 54 53 50 55 10 17ZM34 51L53 32');
svg('route/camp','M5 51L40 9M24 9L59 51H5M22 51L32 35 42 51');
svg('route/fork','M32 54V31L11 10M11 25V10H26M32 31L53 10H38M53 10V25');
svg('route/warden','M11 39L5 14 22 24 32 6 42 24 59 14 53 39 32 57ZM21 34L26 37M43 34L38 37');
svg('fx/axis','M32 3L51 32 32 61 13 32ZM32 20L39 32 32 44 25 32Z','#efbd65','#452948',3);
svg('fx/anchor','M5 23V12L23 5M41 5L59 12V23M59 41V52L41 59M23 59L5 52V41M23 32H41M32 23V41','#ffe0a4');
svg('scenes/crown',Array.from({length:36},(_,i)=>{let xy=(r,a=0)=>[32+r*Math.cos(i*Math.PI/18+a),32+r*Math.sin(i*Math.PI/18+a)].map(v=>v.toFixed(2)).join(' ');return 'M'+xy(20)+'L'+xy(23,-.052)+' '+xy(i%4?26:31)+' '+xy(23,.052)+'Z'}).join(''),'#d39c4a','none',.19)

