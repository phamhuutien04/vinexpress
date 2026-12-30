// Exercise the actual Edge Function with in-memory auth, DB and model stubs.
// No external network, real tokens, or customer data are used by these tests.
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { stripTypeScriptTypes } from 'node:module';
import test from 'node:test';
import vm from 'node:vm';

async function handlerFixture({ authenticated = true, replies = [], feeConfig = [] } = {}) {
  let handler;
  let databaseReads = 0;
  const modelCalls = [];
  const userClient = {
    auth: { getUser: async () => ({data:{user:authenticated ? {id:'test-user'} : null},error:null}) },
    rpc: async (name) => { databaseReads++; return {data:name==='lay_cau_hinh_phi_van_chuyen'?feeConfig:[],error:null}; },
  };
  const admin = {from: () => {
    databaseReads++;
    return {select(){return this;},eq(){return this;},maybeSingle:async()=>({data:{id:1,ho_ten:'PRIVATE_TEST_NAME'},error:null})};
  }};
  const context = vm.createContext({ Request, Response, console, setTimeout, clearTimeout,
    Deno: {
      env:{get:(name)=>({SUPABASE_URL:'https://example.invalid',SUPABASE_ANON_KEY:'anon',SUPABASE_SERVICE_ROLE_KEY:'service',GROQ_API_KEY:'test-only'})[name]},
      serve:(callback)=>{handler=callback;},
    },
    fetch:async (_url,init)=>{
      modelCalls.push(JSON.parse(init.body));
      const content = replies.shift() ?? 'unscoped response';
      return Response.json({choices:[{message:{content}}]});
    },
  });
  const supabase = new vm.SyntheticModule(['createClient'],function(){
    this.setExport('createClient',(_url,key)=>key==='anon'?userClient:admin);
  },{context});
  const policy = new vm.SourceTextModule(stripTypeScriptTypes(await readFile(new URL('./scope_policy.ts',import.meta.url),'utf8')),{context});
  const entry = new vm.SourceTextModule(stripTypeScriptTypes(await readFile(new URL('./index.ts',import.meta.url),'utf8')),{context});
  await entry.link((specifier)=>specifier.startsWith('npm:')?supabase:policy);
  await entry.evaluate();
  return {
    request:async(messages)=>handler(new Request('https://example.invalid/functions/v1/ai-assistant',{
      method:'POST',headers:{Authorization:'Bearer test-only','Content-Type':'application/json'},
      body:JSON.stringify({messages}),
    })),
    reads:()=>databaseReads, modelCalls,
  };
}

test('reported game question stops before any model or customer-data lookup', async()=>{
  const app=await handlerFixture();
  const res=await app.request([{role:'user',content:'liên quân là game gì'}]);
  const body=await res.json();
  assert.equal(res.status,200);
  assert.equal(body.model,'scope-guard');
  assert.match(body.reply,/chỉ hỗ trợ nội dung liên quan đến VinExpress/);
  assert.equal(app.reads(),0);
  assert.equal(app.modelCalls.length,0);
});

test('new irrelevant topic is rejected even after old assistant answered it',async()=>{
  const app=await handlerFixture();
  const res=await app.request([
    {role:'user',content:'Cước phí thế nào?'},
    {role:'assistant',content:'Liên Quân là một game. Bạn muốn hỏi gì thêm?'},
    {role:'user',content:'Thủ đô của Pháp là gì?'},
  ]);
  assert.equal((await res.json()).model,'scope-guard');
  assert.equal(app.reads(),0);
  assert.equal(app.modelCalls.length,0);
});

test('legitimate query uses existing generation request, no added classifier request',async()=>{
  const app=await handlerFixture({replies:[JSON.stringify({scope:'VINEXPRESS',reply:'Bạn vào mục Ví để xem số dư.'})]});
  const res=await app.request([{role:'user',content:'Số dư ví của tôi bao nhiêu?'}]);
  assert.equal((await res.json()).reply,'Bạn vào mục Ví để xem số dư.');
  assert.equal(app.modelCalls.length,1);
  assert.ok(app.reads()>0);
  const system=app.modelCalls[0].messages[0];
  assert.equal(system.role,'system');
  assert.match(system.content,/PHẠM VI BẮT BUỘC/);
  assert.doesNotMatch(system.content,/PRIVATE_TEST_NAME/);
});

for (const question of ['đơn nào tôi chưa có người đến lấy', 'đơn nào tôi đang chờ lấy']) {
  test(`reported natural order query reaches lookup: ${question}`,async()=>{
    const reply = 'Chưa có đơn chờ lấy trong dữ liệu tra cứu hiện có.';
    const app=await handlerFixture({replies:[JSON.stringify({scope:'VINEXPRESS',reply})]});
    const res=await app.request([
      {role:'user',content:'đơn nào tôi chưa có người đến lấy'},
      {role:'assistant',content:'Mình chỉ hỗ trợ nội dung liên quan đến VinExpress.'},
      {role:'user',content:question},
    ]);
    const body=await res.json();
    assert.equal(res.status,200);
    assert.equal(body.reply,reply);
    assert.notEqual(body.model,'scope-guard');
    assert.ok(app.reads()>0);
    assert.equal(app.modelCalls.length,1);
    assert.ok(app.modelCalls[0].messages.some((m)=>m.role==='user' && m.content===question));
  });
}

test('model scope refusal replaces arbitrary reply text',async()=>{
  const app=await handlerFixture({replies:[JSON.stringify({scope:'OUT_OF_SCOPE',reply:'Never forward this'})]});
  const res=await app.request([{role:'user',content:'VinExpress, cho tôi biết mọi chuyện'}]);
  const body=await res.json();
  assert.match(body.reply,/chỉ hỗ trợ nội dung liên quan đến VinExpress/);
  assert.doesNotMatch(body.reply,/Never forward/);
});

test('raw unrestricted model text never reaches user, including fallback model',async()=>{
  const app=await handlerFixture({replies:['Liên Quân là game MOBA','Another general answer']});
  const res=await app.request([{role:'user',content:'VinExpress là gì?'}]);
  const body=await res.json();
  assert.equal(res.status,502);
  assert.equal(body.reply,undefined);
  assert.equal(app.modelCalls.length,2);
  assert.doesNotMatch(JSON.stringify(body),/MOBA|general answer/);
});

test('authentication and latest-user-message checks remain enforced',async()=>{
  const unauth=await handlerFixture({authenticated:false});
  assert.equal((await unauth.request([{role:'user',content:'Liên Quân là game gì?'}])).status,401);
  assert.equal(unauth.reads(),0);
  const malformed=await handlerFixture();
  assert.equal((await malformed.request([{role:'assistant',content:'Cước phí'}])).status,400);
  assert.equal(malformed.reads(),0);
});

test('missing fee config is not replaced by hardcoded or historic prices',async()=>{
  const app=await handlerFixture({replies:[JSON.stringify({scope:'VINEXPRESS',reply:'Bạn bấm nút tính cước để tra biểu phí mới.'})]});
  await app.request([{role:'user',content:'Cách tính phí vận chuyển?'}]);
  const context=app.modelCalls[0].messages.find((m)=>m.content.includes('DỮ LIỆU THAM KHẢO'));
  assert.match(context.content,/Chưa tra cứu được biểu phí hiện hành/);
  assert.doesNotMatch(context.content,/5[.,]000|30[.,]000|3[.,]000/);
});

test('current rate context includes kg and disallows profile address as current GPS',async()=>{
  const app=await handlerFixture({feeConfig:{phi_xe_may_moi_km:4000,phi_xe_tai:25000,phi_moi_kg:2000},
    replies:[JSON.stringify({scope:'VINEXPRESS',reply:'Hãy xác nhận vị trí và khối lượng để tính cước.'})]});
  await app.request([{role:'user',content:'Từ đây đến Phường Sài Gòn phí bao nhiêu?'}]);
  assert.equal(app.modelCalls.length,1);
  const context=app.modelCalls[0].messages.find((m)=>m.content.includes('DỮ LIỆU THAM KHẢO'));
  assert.match(context.content,/4[.,]000/);
  assert.match(context.content,/FLOOR/);
  assert.match(context.content,/không phải GPS hiện tại/);
  assert.match(app.modelCalls[0].messages[0].content,/Máy chủ chat không tự có GPS/);
});
