// Run from the project root with Node and sharp. All coordinates are native pixels.
const sharp = require('sharp'), fs = require('fs')
let w,h,p
function start(x,y){w=x;h=y;p=Buffer.alloc(w*h*4)}
function box(x,y,a,b,c){
  for(let j=Math.max(0,y);j<Math.min(h,y+b);j++)
    for(let i=Math.max(0,x);i<Math.min(w,x+a);i++)
      p.writeUInt32BE(parseInt(c+'ff',16),(j*w+i)*4)
}
// Palette swaps use the same pixel coordinates for every heraldic variant.
const source = '832036 df3940 ffe89b cb8139 fff6d8 221a36 352044 562747 86334a b64044 df5a41 f58748 ffb95e f3bd82 ffdf89 bc4646 773245 47213a 20182e 171527 54304a 191328 211326 fd5342 ffae55 120f21 201729'.split(' ')
const variants = {
  frost:'18429a 419aff ffffff 75c5ff ffffff 071639 0e2862 18428c 245fc6 4685df 73b9fa b0dbff e3f7ff dceeff ffffff 80baff 326597 183d73 092042 081635 295895 07112d 112744 e6f7ff bdefff 060e22 102347',
  grove:'12614b 34b87c fff19e c0a855 fffde6 082026 0e3734 155447 227255 48935f 8dbf72 c2d882 f3e694 ddffc0 fff6b0 74b875 326653 18443c 0b2d26 081e1a 235742 061912 10261c f6d560 ffea79 061811 102d25',
  iris:'63268c cd71fc fff5ff d69cfa fff4fa 210e44 361660 562492 8942af b75ac3 de7fb5 fda4c9 ffc6d7 f5c7ff fff4e7 aa5cc3 713c91 462466 291435 1c0c31 5c3089 170d2a 25132b ff9ac9 ffbfda 10091c 28163c'
}
function save(name){
  const write = (buf, suffix) => sharp(buf,{raw:{width:w,height:h,channels:4}}).png().toFile('assets/'+name+suffix+'.png')
  write(p,'')
  for (const [id,palette] of Object.entries(variants)) {
    const values=palette.split(' ')
    if(values.length !== source.length) throw Error(id)
    const map=new Map(source.map((v,i)=>[parseInt(v,16),parseInt(values[i],16)]))
    const copy=Buffer.from(p)
    for(let i=0;i<copy.length;i+=4){
      const color=copy.readUIntBE(i,3)
      if(map.has(color))copy.writeUIntBE(map.get(color),i,3)
    }
    write(copy,'-'+id)
  }
}
const knight=[
'          kkkkkkk',
'        kkrRRRRRRkk',
'       krRYYYRRRrrrk',
'       kRRrrkkkkrRrk',
'       krRrk   kkrRrk',
'      kkGGGkk    krRk',
'    kkSSYYSSSkk   krk',
'   kSWWYYGSSsssk   kk',
'   kSWSSYGsssdsk',
'  kGGGGGYYGGGGGGk',
'  kskkkkYGkkkkksk',
'  kSddkkYGkkkddsk',
'  kWSSSSYGSSsssdk',
'  kSWsdsYGsdsdssk',
'  kSSsdsYGsdsdsdk',
'   kSsdsYGsdsddk',
'   krkssYGssdkRk',
'  kRRrkkGGkkRRrrk',
' kGSWsrRRRRrrsWSGk',
'kGSWSSskGGksSSSSsGk',
'ksssssdkYYkdsssssdk',
' kkkkkkkkkkkkkkkkk']
const colors={k:'120e1c',r:'832036',R:'df3940',Y:'ffe89b',G:'cb8139',W:'fff6d8',S:'b4c6ce',s:'6b7896',d:'36405d'}
start(22,22)
let svg=''
knight.forEach((row,y)=>[...row].forEach((v,x)=>{if(colors[v]){
 box(x,y,1,1,colors[v]);svg+='<rect x="'+x+'" y="'+y+'" width="1" height="1" fill="#'+colors[v]+'"/>'
}}))
save('knight')
fs.writeFileSync('assets/icon.svg','<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 22 22">'+svg+'</svg>')
start(224,44)
let seed=14
function rand(n){seed=(1664525*seed+1013904223)>>>0;return Math.floor(seed/4294967296*n)}
const sky=['221a36','352044','562747','86334a','b64044','df5a41','f58748','ffb95e']
for(let y=0;y<44;y++)for(let x=0;x<w;x++)box(x,y,1,1,sky[Math.min(7,Math.floor((y+rand(2))/5))])
for(let i=0;i<47;i++)box(rand(w),rand(18),1,1,'f3bd82')
for(let y=-10;y<=10;y++){
 let a=Math.round(Math.sqrt(105-y*y));box(164-a,21+y,2*a+1,1,'ffdf89')
}
for(let i=0;i<40;i++)box(rand(w),12+rand(20),rand(16),1,'bc4646')
for(let l=0;l<3;l++){
 let y=28+4*l
 for(let x=0;x<w;x++){
 y=Math.max(21+5*l,Math.min(33+4*l,y+rand(3)-1))
 box(x,y,1,44,['773245','47213a','20182e'][l])
 }
}
function tower(x,y,b,roof){
 box(x,y,b,44,'171527');box(x,y,2,44,'54304a')
 box(x-1,y,b+2,2,'171527')
 if(roof){
 for(let i=0;i<=b;i++){let a=Math.round(i*.52);box(x+(b>>1)-a,y-b+i,2*a+1,1,'191328')}
 box(x+(b>>1),y-b-5,1,7,'211326');box(x+(b>>1)+1,y-b-5,6,2,'fd5342')
 }else for(let i=-1;i<=b;i+=3)box(x+i,y-2,2,2,'171527')
 for(let j=y+4;j<38;j+=6)for(let i=x+2;i<x+b-1;i+=3)if(rand(3))box(i,j,1,2,'ffae55')
}
tower(176,29,37,false);tower(181,21,7,true);tower(190,16,9,true);tower(200,24,7,true);tower(173,26,6,false);tower(208,28,5,false)
for(let i=0;i<28;i++){
 let x=rand(w),y=29+rand(14)
 if(x>150&&x<210)continue
 for(let j=0;j<16;j++){let a=Math.floor(j/4);box(x-a,y+j,2*a+1,1,'120f21')}
}
for(let x=0;x<151;x++)for(let y=0;y<h;y++)if(x<119||rand(32)>x-119)box(x,y,1,1,'201729')
save('keep')
