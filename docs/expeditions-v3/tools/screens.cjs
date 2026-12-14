const {chromium}=require("playwright-core"),assert=require('node:assert');
(async()=>{const b=await chromium.launch({executablePath:process.env.CHROME||'/usr/bin/google-chrome',args:['--no-sandbox']});
try{
const p=await b.newPage({viewport:{width:1152,height:648}});
const errors=[];p.on('pageerror',e=>errors.push(String(e)));p.on('requestfailed',r=>errors.push(r.url()));
const click=t=>p.getByText(t,{exact:true}).first().click({timeout:2500});
const shot=async name=>{await p.evaluate(()=>document.fonts.ready);await p.mouse.move(1,1);await p.screenshot({path:'preview/'+name+'.png'})};
await p.goto(require('node:url').pathToFileURL(process.cwd()+'/preview/index.html').href);
await shot('start');await click('В путь');await shot('supplies');await click('В сумку');await shot('route');await click('Поражение');await click('К выбору вериг');
assert.equal(await p.locator('.won').count(),2);
await click('Взять все');await click('В путь');
assert.deepEqual(await p.evaluate(()=>choices.map(x=>x.id)),['time_tear','second_tree','giant_ashes']);
for(let i=0;i<5;i++){await click(i<2?'В сумку':'Пропустить');await click('Победа в бою')}
await shot('mirror');await click('Вернуться к Древу');assert.equal(await p.locator('.won').count(),9);assert.deepEqual(errors,[]);console.log('OK');
}finally{await b.close()}})()
