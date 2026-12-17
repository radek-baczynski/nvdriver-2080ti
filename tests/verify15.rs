const PAGE_4K:u64=4096;
const PAGE_64K:u64=65536;
include!("map15.rs");
fn predicted(a:u32)->bool{
 let x=a>>9;
 let h=a>>6;
 let mut y=(a&15)^((a>>1)&16)^26;
 for (i,m) in [0x9f34,0xf4ac,0xd41f,0x77a5,0xcc44].iter().enumerate(){
    y^=((x&m).count_ones()&1)<<i;
 }
 let v=4+(y&1)*4+((y>>1)&1)*9+((y>>2)&1)+((y>>3)&1)*3+((y>>4)&1)*6;
 if (v+11-h%11)%11!=5{return false;}
 let q=h/11;
 [(0x8e718e71u32,0x169du32),(0x455dbaa2,0x09d3),(0x2bd42bd4,0x1274),(0xeff71008,0x7fff)].iter()
  .all(|(m,k)| ((m>>y)&1)==((q&k).count_ones()&1))
}
fn main(){
 let mut n=0u64; let mut bad=0; let mut off=0;
 for p in 0..(22u64<<18){
   if p%16==0 {off=0;}
   if (0..4).any(|j|predicted((p as u32)*4+j)){bad+=1;continue;}
   assert_eq!(c15_at(0,n*4096),Some(p*4096));
   assert_eq!(c15_at((p/16)*65536,off*4096+4095),Some(p*4096+4095));
   off+=1;n+=1;
 }
 assert_eq!(c15_at(0,n*4096),None);
 assert_eq!(n,22016*256);assert_eq!(bad,512*256);
 for block in 0..(22u64<<14){
  let base=block*PAGE_64K;
  for mb in [1,2,3,7,10,16,48,64,96,256,512,1024,21504] {
   let len=mb<<20;
   if base+c15_reserve(len)<=22u64<<30{
    assert!(c15_at(base,len-1).unwrap()<base+c15_reserve(len));
   }
  }
 }
 println!("PASS {} distinct ordered pages, rejected {} pages. {} MiB.",n,bad,n/256);
}
