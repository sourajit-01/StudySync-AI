const assert = require('node:assert/strict');
// Exercise SDK callable handlers against local Auth, Firestore and Storage only.
if (process.env.FIRESTORE_EMULATOR_HOST !== '127.0.0.1:8080' ||
    process.env.FIREBASE_AUTH_EMULATOR_HOST !== '127.0.0.1:9099' ||
    process.env.FIREBASE_STORAGE_EMULATOR_HOST !== '127.0.0.1:9199') {
  throw new Error('Run this only with the local Firebase Emulator Suite; see BACKEND.md.');
}
delete process.env.STORAGE_EMULATOR_HOST;
const use = require('node:module').createRequire(__dirname + '/../index.js');
const { initializeApp } = use('firebase-admin/app');
const { getAuth } = use('firebase-admin/auth');

process.env.FIREBASE_AUTH_EMULATOR_HOST = '127.0.0.1:9099';

process.env.FIREBASE_CONFIG = JSON.stringify({projectId:'demo-studysync',storageBucket:'demo-studysync.appspot.com'});
process.env.GCLOUD_PROJECT = 'demo-studysync';
const authAdmin = getAuth(initializeApp({projectId:'demo-studysync'}, 'integration'));
const endpoints = use('./index.js');

const p = 'demo-studysync';
const authApi = 'http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:';
const fire = 'http://127.0.0.1:8080/v1/projects/' + p + '/databases/(default)/documents';
async function request(path, tok, body, method = body == null ? 'GET' : 'POST') {
 const res = await fetch(path,{method,headers:{...(tok ? {Authorization:'Bearer '+tok} : {}),...(body == null ? {}:{'Content-Type':'application/json'})},...(body == null ? {} : {body:JSON.stringify(body)})});
 return [res.status, await res.json()];
}
async function client(i, verify = true) {
 const email = 'tester'+i+'-'+Date.now()+'@example.test';
 const password = 'testCrypt0!'+i;
 const u = await authAdmin.createUser({email,password,emailVerified:verify});
 const result = await request(authApi+'signInWithPassword?key=fake-key', null, {email,password,returnSecureToken:true});
 assert.equal(result[0],200,JSON.stringify(result));
 return [u.uid,result[1].idToken];
}

async function call(route, t, x) {
 const token = t && await authAdmin.verifyIdToken(t);
 const auth = token ? {uid:token.uid,token} : undefined;
 try {return [200,{result:await endpoints[route].run({auth,data:x})}];}
 catch(e) {
  if(!e.httpErrorCode) throw e;
  return [e.httpErrorCode.status,{error:{code:e.code,msg:e.message}}];
 }
}
const ai = (t,x)=>call('studyAi', t, x);

const msgCommit = (gid,id,senderId,tok) => request(fire+':commit',tok,{writes:[{update:{name:'projects/'+p+'/databases/(default)/documents/groups/'+gid+'/messages/'+id,fields:{text:{stringValue:'Looks good'},senderId:{stringValue:senderId}}},updateTransforms:[{fieldPath:'createdAt',setToServerValue:'REQUEST_TIME'}]}]});
(async()=>{
 const [a,at] = await client(1);
 const [b,bt] = await client(2);
 const [c,ct] = await client(3,false);
 // AI input validation is tested without calls to Google's live provider.
 assert.equal((await ai(null,{mode:'chat',prompt:'Explain the topic'}))[0],401);
 assert.equal((await ai(ct,{mode:'chat',prompt:'Explain the topic'}))[0],403);
 assert.equal((await ai(at,{mode:'unknown',prompt:'Explain the topic'}))[0],400);
 const made = await call('createStudyGroup',at,{name:'Flutter study group'});
 assert.equal(made[0],200,JSON.stringify(made));
 const gid = made[1].result.id;
 assert.match(gid,/^[A-Z0-9]{12}$/);
 assert.equal((await request(fire+'/groups/'+gid,bt))[0],403);
 assert.equal((await request(fire+'/groups/'+gid,at))[0],200);
 assert.equal((await request(fire+':runQuery',at,{structuredQuery:{from:[{collectionId:'groups'}],where:{fieldFilter:{field:{fieldPath:'memberIds'},op:'ARRAY_CONTAINS',value:{stringValue:a}}}}}))[0],200);
 const recordUrl = fire+'/users/'+a+'/records/test_1';
 const recordData = {fields:{collection:{stringValue:'assignments'},id:{stringValue:'1'},data:{mapValue:{fields:{title:{stringValue:'Study Flutter'}}}},updatedAt:{integerValue:String(Date.now())}}};
 assert.equal((await request(recordUrl,at,recordData,'PATCH'))[0],200);
 assert.equal((await request(recordUrl,at))[0],200);
 assert.equal((await request(recordUrl,bt))[0],403);
 assert.equal((await msgCommit(gid,'before',b,bt))[0],403);
 assert.equal((await call('joinStudyGroup',bt,{code:gid}))[0],200);
 const m = await msgCommit(gid,'real',b,bt);
 assert.equal(m[0],200,JSON.stringify(m));
 assert.equal((await msgCommit(gid,'spoof',a,bt))[0],403);
 
 assert.equal((await call('reportStudyMessage',at,{id:gid,messageId:'real',reason:'review this example'}))[0],200);
 assert.equal((await call('removeStudyGroupMember',bt,{id:gid,memberId:a}))[0],403);
 assert.equal((await call('removeStudyGroupMember',at,{id:gid,memberId:b}))[0],200);
 assert.equal((await request(fire+'/groups/'+gid,bt))[0],403);
 assert.equal((await call('joinStudyGroup',bt,{code:gid}))[0],200);
 const device = (uid,tok,token) => request(fire+':commit',tok,{writes:[{update:{name:'projects/'+p+'/databases/(default)/documents/users/'+uid+'/devices/test-device',fields:{token:{stringValue:token}}},updateTransforms:[{fieldPath:'updatedAt',setToServerValue:'REQUEST_TIME'}]}]});
 assert.equal((await device(a,at,'fake-notification-token-good-length'))[0],200);
 assert.equal((await device(a,bt,'fake-notification-token-good-length'))[0],403);
 assert.equal((await device(c,ct,'fake-notification-token-good-length'))[0],403);

 assert.equal((await call('leaveStudyGroup',at,{id:gid}))[0],200);
 assert.equal((await request(fire+'/groups/'+gid,at))[0],403);
 const still = await request(fire+'/groups/'+gid,bt);
 assert.equal(still[0],200,JSON.stringify(still));
 assert.equal(still[1].fields.ownerId.stringValue,b);

 const object = 'users/'+a+'/resources/fixture/chapter.txt';
 const storage = 'http://127.0.0.1:9199/v0/b/' + p + '.appspot.com/o';
 const uploaded = await fetch(storage+'?name='+encodeURIComponent(object), {method:'POST',
  headers:{Authorization:'Firebase '+at,'Content-Type':'text/plain','X-Goog-Upload-Protocol':'raw'}, body:'Test document'});
 assert.equal(uploaded.status,200,await uploaded.text());
 const wrongUpload = await fetch(storage+'?name='+encodeURIComponent('users/'+a+'/resources/fixture/bad.exe'), {method:'POST',
  headers:{Authorization:'Firebase '+at,'Content-Type':'application/x-msdownload','X-Goog-Upload-Protocol':'raw'}, body:'MIME reject'});
 assert.equal(wrongUpload.status,403,await wrongUpload.text());
 const readStorage = who => fetch(storage+'/'+encodeURIComponent(object)+'?alt=media',{headers:{Authorization:'Firebase '+who}});
 assert.equal((await readStorage(at)).status,200);
 assert.equal((await readStorage(bt)).status,403);
 const deleted = await call('deleteStudyAccount',at,{});

 assert.equal(deleted[0],200,JSON.stringify(deleted));
 assert.equal((await request(recordUrl,at))[0],403);
 assert.equal((await readStorage(at)).status,403);
 await assert.rejects(authAdmin.getUser(a), /no user record/i);
 console.log('Emulator integration passes: AI authorization and validation, cross-user denial, group lifecycle and owner transfer, message spoof rejection, reporting, device-token access, Storage file and access rules, and account deletion.');
})().catch(e=>{console.error(e);process.exitCode=1;});
