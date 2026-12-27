#!/bin/bash
# NurOS: tek dosyadan ISO derler
set -e
sudo apt-get update
sudo apt-get install -y gcc binutils genisoimage
mkdir -p nuros-src && cd nuros-src
cat > boot.S <<'NUR_SON'
.code16
.global _start
_start:
  cli
  xor %ax,%ax
  mov %ax,%ds
  mov %ax,%es
  mov %ax,%ss
  mov $0x7c00,%sp
  sti
  mov %dl,drive
  mov $0x1000,%bx
  mov $1,%si            /* LBA */
load:
  mov %si,%ax
  mov $18,%cl
  div %cl               /* al=track*2+head, ah=sector */
  mov %ah,%cl
  inc %cl
  mov %al,%ch
  shr $1,%ch
  mov %al,%dh
  and $1,%dh
  mov drive,%dl
  mov $0x0201,%ax
  int $0x13
  jc fail
  add $512,%bx
  inc %si
  cmp $SECTORS,%si
  jbe load
  mov $0x1130,%ax
  mov $6,%bh
  int $0x10             /* BIOS 8x16 font: es:bp */
  xor %eax,%eax
  mov %es,%ax
  shl $4,%eax
  movzwl %bp,%ebx
  add %ebx,%eax
  mov %eax,0x600
  xor %ax,%ax
  mov %ax,%es
  movl $0x32454256,0x800  /* "VBE2" */
  mov $0x4f00,%ax
  mov $0x800,%di
  int $0x10
  cmp $0x4f,%ax
  jne fail
  lfs 0x80e,%si
next:
  mov %fs:(%si),%cx
  add $2,%si
  cmp $0xffff,%cx
  je fail
  mov $0x4f01,%ax
  mov $0x500,%di
  int $0x10
  cmp $0x4f,%ax
  jne next
  testb $0x80,0x500
  jz next
  cmpw $1024,0x512
  jne next
  cmpw $768,0x514
  jne next
  cmpb $24,0x519
  jb next
  mov %cx,%bx
  or $0x4000,%bx
  mov $0x4f02,%ax
  int $0x10
  cmp $0x4f,%ax
  jne next
  cli
  in $0x92,%al
  or $2,%al
  out %al,$0x92
  lgdt gdtr
  mov %cr0,%eax
  or $1,%eax
  mov %eax,%cr0
  ljmp $8,$pm
fail:
  mov $0x0e45,%ax
  int $0x10
  hlt
  jmp fail
.code32
pm:
  mov $16,%ax
  mov %ax,%ds
  mov %ax,%es
  mov %ax,%ss
  mov %ax,%fs
  mov %ax,%gs
  mov $0x90000,%esp
  mov $0x1000,%eax
  jmp *%eax
.align 8
gdt: .quad 0, 0x00cf9a000000ffff, 0x00cf92000000ffff
gdtr: .word 23
      .long gdt
drive: .byte 0
.org 510
.word 0xaa55

NUR_SON
cat > kernel.c <<'NUR_SON'
typedef unsigned char u8; typedef unsigned short u16; typedef unsigned u32;
extern char __bss_start[], __bss_end[];
void kmain(void);
__attribute__((section(".entry"))) void _start(void){
  for(char*p=__bss_start;p<__bss_end;p++)*p=0;
  kmain(); for(;;);
}
static void outb(u16 p,u8 v){__asm__ volatile("outb %0,%1"::"a"(v),"Nd"(p));}
static u8 inb(u16 p){u8 v;__asm__ volatile("inb %1,%0":"=a"(v):"Nd"(p));return v;}
#define W 1024
#define H 768
static u32*const back=(u32*)0x200000;
static int mx=512,my=384,term,about,menu,n,web,page,isl;
static char line[40],reply[64]="'yardim' yazin";

static void rect(int x,int y,int w,int h,u32 c){
  for(int j=y<0?0:y;j<y+h&&j<H;j++)for(int i=x<0?0:x;i<x+w&&i<W;i++)back[j*W+i]=c;
}
static void box(int x,int y,int w,int h,u32 c){
  rect(x+8,y,w-16,h,c);
  for(int j=0;j<8;j++){int d=j<1?5:j<2?3:j<4?2:j<6?1:0;
    rect(x+8-8+d,y+j,8-d,1,c);rect(x+w-8,y+j,8-d,1,c);
    rect(x+d,y+h-1-j,8-d,1,c);rect(x+w-8,y+h-1-j,8-d,1,c);}
  rect(x,y+8,8,h-16,c);rect(x+w-8,y+8,8,h-16,c);
}
static void text(int x,int y,const char*s,u32 c){
  const u8*font=(const u8*)*(volatile u32*)0x600;
  for(;*s;s++,x+=8)for(int j=0;j<16;j++){u8 b=font[(u8)*s*16+j];
    for(int i=0;i<8;i++)if(b&(128>>i))back[(y+j)*W+x+i]=c;}
}
#define a_blue 0x2563eb
static void window(int x,int y,const char*title){
  box(x-2,y-2,444,264,0x0f172a);box(x,y,440,260,0x1e293b);
  text(x+16,y+10,title,0xf8fafc);box(x+408,y+8,20,20,a_blue);text(x+414,y+10,"x",0xffffff);
}
static void draw(void){
  u32 a=0x2563eb;
  rect(0,0,W,H,0x334155);
  box(40,40,64,64,a);text(60,64,">_",0xffffff);text(44,112,"Terminal",0xffffff);
  box(40,150,64,64,a);text(68,174,"i",0xffffff);text(40,222,"Hakkinda",0xffffff);
  if(about){window(520,120,"Hakkinda");text(536,170,"NurOS 0.2",0xf8fafc);text(536,194,"Kendi cekirdegimiz. Linux degil.",0x94a3b8);}
  if(term){window(180,330,"Terminal");line[n]=0;text(196,380,reply,0x94a3b8);text(196,408,">",a);text(212,408,line,0xf8fafc);text(212+n*8,408,"_",a);}
  box(40,260,64,64,a);text(60,284,"www",0xffffff);text(40,332,"Tarayici",0xffffff);
  if(web){window(480,400,"Tarayici (internetsiz)");rect(496,440,408,24,0xffffff);
    text(504,444,page?"nur://hakkinda":"nur://ana",0x0f172a);
    text(496,484,page?"NurOS kendi cekirdegini kullanir.":"Ana sayfaya hos geldiniz!",0xffffff);
    text(496,520,page?"< Ana sayfa":"Hakkinda >",0x60a5fa);}
  if(isl){box(352,10,320,88,0x000000);text(456,28,"NurOS 0.3",0xffffff);
    text(392,60,term?"Terminal acik":web?"Tarayici acik":"Her sey yolunda",0x60a5fa);}
  else{box(432,10,160,32,0x000000);text(468,18,"NurOS",0xffffff);}
  rect(0,H-48,W,48,0x0f172a);box(12,H-40,90,32,a);text(33,H-32,"Menu",0xffffff);
  if(menu){box(12,H-164,180,108,0x1e293b);text(28,H-150,"Terminal",0xffffff);text(28,H-118,"Hakkinda",0xffffff);text(28,H-86,"Tarayici",0xffffff);}
}
static void show(void){
  u8*info=(u8*)0x500;int pitch=*(u16*)(info+16),bpp=info[25]/8;u8*fb=(u8*)*(u32*)(info+40);
  draw();
  for(int y=0;y<H;y++){u8*row=fb+y*pitch;
    for(int x=0;x<W;x++){u32 c=back[y*W+x];
      int dx=x-mx,dy=y-my;
      if(dx>=0&&dy>=0&&dy<18&&dx<=dy*2/3)c=(dx==0||dx==dy*2/3||dy==17)?0:0xffffff;
      row[x*bpp]=c;row[x*bpp+1]=c>>8;row[x*bpp+2]=c>>16;}}
}
static int in(int x,int y,int w,int h){return mx>=x&&mx<x+w&&my>=y&&my<y+h;}
static void click(void){
  if(isl?in(352,10,320,88):in(432,10,160,32)){isl=!isl;return;}
  if(menu){menu=0;
    if(in(12,H-156,180,32))term=1;else if(in(12,H-124,180,32))about=1;else if(in(12,H-92,180,32))web=1;
    return;}
  if(in(12,H-40,90,32)){menu=1;return;}
  if(web&&in(888,408,20,20))web=0;
  else if(web&&in(496,520,96,16))page=!page;
  else if(term&&in(588,338,20,20))term=0;
  else if(about&&in(928,128,20,20))about=0;
  else if(in(40,40,64,92))term=1;
  else if(in(40,150,64,92))about=1;
  else if(in(40,260,64,92))web=1;
}
static int eq(const char*a,const char*b){while(*a&&*a==*b){a++;b++;}return *a==*b;}
static void say(const char*s){int i=0;while(s[i]&&i<63){reply[i]=s[i];i++;}reply[i]=0;}
static void type(u8 s){
  static const char map[58]="\0\0001234567890-=\b\0qwertyuiop[]\n\0asdfghjkl;'`\0\\zxcvbnm,./\0\0\0 ";
  if(!term||s>=58||!map[s])return;
  char c=map[s];
  if(c=='\b'){if(n)n--;}
  else if(c=='\n'){line[n]=0;n=0;
    say(eq(line,"yardim")?"yardim, merhaba, kapat":eq(line,"merhaba")?"Merhaba!":eq(line,"kapat")?(term=0,""):"Bilinmeyen komut.");}
  else if(n<39)line[n++]=c;
}
static void wr(u16 p,u8 v){while(inb(0x64)&2);outb(p,v);}
void kmain(void){
  wr(0x64,0xA8);wr(0x64,0xD4);wr(0x60,0xF4);
  u8 p[3];int k=0,old=0;
  show();
  for(;;){
    u8 st=inb(0x64);
    if(!(st&1))continue;
    u8 d=inb(0x60);
    if(!(st&0x20)){type(d);show();continue;}
    if(k==0&&(d==0xFA||!(d&8)))continue;
    p[k++]=d;
    if(k<3)continue;
    k=0;
    mx+=p[1]-((p[0]&0x10)?256:0);my-=p[2]-((p[0]&0x20)?256:0);
    mx=mx<0?0:mx>W-1?W-1:mx;my=my<0?0:my>H-1?H-1:my;
    int down=p[0]&1,pressed=down&&!old;old=down;
    if(pressed)click();
    if(pressed||!(inb(0x64)&1))show();
  }
}

NUR_SON
cat > link.ld <<'NUR_SON'
SECTIONS{ . = 0x1000;
 .text : { *(.entry) *(.text*) }
 .rodata : { *(.rodata*) }
 .data : { *(.data*) }
 .bss : { __bss_start = .; *(.bss*) *(COMMON) __bss_end = .; } }

NUR_SON
cat > build.sh <<'NUR_SON'
#!/bin/sh
set -e
gcc -m32 -ffreestanding -fno-pie -fno-stack-protector -fno-builtin -fno-tree-loop-distribute-patterns -fno-asynchronous-unwind-tables -mgeneral-regs-only -O2 -c kernel.c
ld -m elf_i386 -T link.ld -o kernel.elf kernel.o
objcopy -O binary kernel.elf kernel.bin
S=$(( ($(stat -c%s kernel.bin)+511)/512 ))
as --32 --defsym SECTORS=$S boot.S -o boot.o
ld -m elf_i386 -Ttext 0x7c00 --oformat binary -o boot.bin boot.o
mkdir -p iso
cat boot.bin kernel.bin > iso/nuros.img
truncate -s 1474560 iso/nuros.img
genisoimage -quiet -V NUROS -b nuros.img -c boot.cat -o nuros.iso iso

NUR_SON
sh build.sh
cp nuros.iso ..
echo "Hazir: nuros.iso"
