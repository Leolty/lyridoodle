/// One warm cel palette for both animals, with eyes inset in the head.
extension Painter {
  static let coat = #"""
    vertex float4 tileVertex(uint i [[vertex_id]]) {
      return float4(i==1 ? 3 : -1,i==2 ? 3 : -1,0,1);
    }
    // Palette values and ramps are tuned for the sRGB character tile.
    float3 swatch(uint value) {
        return float3((value>>16)&255u,(value>>8)&255u,value&255u)/255.;
    }
    constant float3 ivory=float3(1.,.965,.848);
    constant float3 cocoa=float3(.280,.115,.145);
    constant float3 orange=float3(1.,.485,.165);
    constant float3 gold=float3(1.,.706,.178);
    float3 faceColor(float3 q,constant Skull &k,float aa) {
        float3 m=float3(q.xy,abs(q.z));
        float2 o=orbit(q,k);
        float3 coat;
        if(dog) {
            float blade=max(0.,3.6-m.y);
            float blaze=1.83+.081*blade*blade+.02*(m.y-4.)*(m.y-4.)-m.z;
            float mask=max(blaze,-m.y-3.72+.007*m.z*m.z);
            coat=mix(gold,ivory,smoothstep(-aa,aa,mask)*max(smoothstep(-1.,1.8,m.x),soft(m.y+5.,1.05)));
        } else {
            float edge=m.y+3.1-.045*(m.z-6.5)*(m.z-6.5)-.73*max(0.,m.x-9.);
            coat=mix(orange,ivory,soft(edge,aa));
        }
        float3 tint=dog?swatch(0xff8166):swatch(0xff8275);
        float2 c=(o-float2(1.1,dog?-4.81:-4.29))/float2(3.35,1.52);
        float blush=soft(length(c)-.80,.35+aa*.35)*smoothstep(2.5,6.,m.x);
        coat=mix(coat,tint,.72*blush);
        float raise=m.z==q.z?k.lids.z:k.lids.w;
        float2 brow=float2(o.x+.17,o.y-(dog?5.68:5.12)-raise);
        brow.y+=.045*o.x;
        float mark=length(brow*float2(.46,1))-.76;
        coat=mix(coat,dog?swatch(0xb35628):ivory,soft(mark,aa)*step(4.,m.x));
        if(!dog) {
            float2 a=o-float2(2.16,1.74), b=float2(2.08,1.33);
            float t=saturate(dot(a,b)/dot(b,b));
            float flick=length(a-b*t)-mix(.77,.12,t);
            coat=mix(coat,cocoa,soft(flick,aa)*smoothstep(.6,.98,aperture(k))*step(3.,q.x));
        }
        return coat;
    }
    float3 eyeColor(float3 q,constant Skull &k,float aa,float flip) {
        float2 uv=orbit(q,k);
        float2 v=uv*float2(1./3.,1./3.9);
        float a=aperture(k);
        float2 shift=float2(k.gaze.z*sign(q.z)*.19,k.gaze.y*.185);
        v-=shift;
        float e=aa/3.35;
        float3 color=swatch(0x38192b);
        float lower=soft(length((v-float2(0,.20))*float2(.92,.86))-.753,e);
        float honey=smoothstep(.05,.76,-v.y)*soft(length(v*float2(1.,.90))-.84,e);
        color=mix(color,dog?swatch(0xe17936):swatch(0xbe5043),honey);
        color=mix(color,swatch(0x291526),lower);
        float flash=soft(length((v-float2(-.27*flip,.36))*float2(.8,1.))-.298,e);
        float pin=soft(length((v-float2(.35*flip,-.38))*float2(.8,1.))-.127,e);
        color=mix(color,float3(1,.99,.93),max(flash,pin));
        return mix(swatch(0x452029),color,smoothstep(.28,.89,a));
    }

    float3 barrel(float3 p,Field f,constant Bone *b,float aa) {
        float3 chest=b[13].b.xyz;
        float h=p.y-mix(b[12].a.y,chest.y,saturate((p.x-b[12].a.x)/(chest.x-b[12].a.x)));
        float leg=soft(f.leg-f.trunk-.75,.84);
        float3 color=dog?gold:orange;
        float belly=soft(h+4.9,aa)*(1.-leg);
        float bib=soft(chest.x+1.55-p.x+abs(p.z)*.55,aa);
        color=mix(color,ivory,max(belly,bib*(1.-leg)));
        if(dog) {
            float stripe=soft(abs(h-3.54)-1.05,aa)*smoothstep(-23.,-18.,p.x);
            color=mix(color,swatch(0xffdb64),stripe*(1.-bib)*(1.-leg)*smoothstep(-22.,-15.,p.x));
        }
        float sock=soft(f.sock,aa+.11)*leg;
        color=mix(color,dog?swatch(0x91412b):swatch(0x602431),sock);
        return color;
    }

    float3 tailColor(float3 p,constant Bone *b,float3 pigment,float aa) {
        if(dog)return gold;
        // Two curved bands move with the taper, from the root to the nib.
        float3 a=b[19].b.xyz;
        float3 z=normalize(b[22].b.xyz-b[18].b.xyz);
        float3 v=p-a;
        // When the tail curls back, its root can cross the plane at the tip.
        // Limit each band to the curved end of the brush.
        float3 fromTip=p-b[22].b.xyz;
        float radial=length(fromTip);
        float h=-join(-dot(v,z),radial-16.5,4.);
        float w=dot(v,normalize(cross(z,float3(.02,0,1))));
        float border=h+1.65*cos(w*.56)+.12*w;
        float3 color=mix(orange,ivory,smoothstep(-aa,aa,border+1.65));
        float3 tip=normalize(b[22].b.xyz-b[20].a.xyz);
        float end=-join(-dot(fromTip,tip),radial-2.85,3.)+.85*cos(w*.58-1.65)+.12*w;
        float cut=-join(-end-9.5,3.65-h-1.18*cos(.55*w-1.45),1.3);
        return mix(color,pigment,smoothstep(-aa,aa,cut));
    }
    float3 earColor(float3 q,constant Ear &ear,float aa) {
        float3 v=q-ear.root.xyz;
        float down=dot(v,ear.axis.xyz)/ear.root.w;
        v-=ear.bend.xyz*saturate(down)*saturate(down);
        float across=dot(v,cross(ear.axis.xyz,ear.face.xyz));
        float deep=dot(v,ear.face.xyz);
        if(dog) {
            float dip=down+.052*cos(across*.56);
            return mix(swatch(0x9d432a),swatch(0xc56530),smoothstep(.75,.79,dip));
        }
        float3 color=mix(orange,cocoa,smoothstep(.58,.64,down));
        float inset=max(abs(across)-5.35*(.95-down),(.15-down)*9.);
        return mix(color,swatch(0xffb397),soft(inset,aa)*smoothstep(-.45,.75,deep));
    }

    float3 shadeAt(float3 p,float3 ray,constant float4 &face,constant float4 &paint,
                   constant Bone *b,constant Skull &k,float aa) {
        float2 e=float2(.13,-.13);
        float3 normal=0;
        for(int i=0;i<4;i++) {
            float3 o=i==0?e.xyy:i==1?e.yyx:i==2?e.yxy:e.xxx;
            normal+=o*field(p+o,b,k);
        }
        normal=normalize(normal);
        Field f=sampleAt(p,b,k);
        float3 q=faceSpace(p,b,k);
        float3 right=float3(face.x,0,-face.y);
        float3 n=float3(dot(normal,right),normal.y,dot(normal,ray));
        float3 pigment=paint.rgb;
        float3 color=barrel(p,f,b,aa);
        color=mix(color,tailColor(p,b,pigment,aa),soft(f.tail-f.trunk,aa));
        float rest=min(f.trunk,f.tail);
        if(dog) {
            float ring=soft(f.along+5.2,aa);
            float3 ferrule=mix(swatch(0xff688e),swatch(0xffe3b8),ring);
            ferrule=mix(ferrule,swatch(0xd58b59),soft(abs(f.along+7.52)-.40,aa));
            color=mix(color,ferrule,soft(f.tool-rest,aa));
            rest=min(rest,f.tool);
        }
        color=mix(color,faceColor(q,k,aa),soft(f.head-rest,aa));
        rest=min(rest,f.head);
        color=mix(color,earColor(q,k.ear[f.side],aa),soft(f.ear-rest,aa));
        rest=min(rest,f.ear);
        float onNose=soft(f.nose-rest,aa);
        color=mix(color,dog?pigment:swatch(0x381728),onNose);
        rest=min(rest,f.nose);

        // A warm key, a two-value cel shadow and a little reflected peach
        // under the chin. The same light is shared by every surface.
        float ndl=dot(n,float3(-.38,.78,.50));
        float key=smoothstep(.015,.225,ndl);
        float fill=saturate(.5+.5*ndl);
        float3 shade=float3(.84,.66,.76);
        float3 light=mix(shade,float3(1.03,1.01,.99),.31*key+.69*fill);
        float occlusion=1.-saturate(shadeField(p+normal*2.,b,k)/2.);
        float recess=1.-saturate(shadeField(p+normal*4.8,b,k)/4.8);
        light*=1.-float3(.21,.28,.28)*(.49*occlusion+.51*recess);
        // Broad penumbra where a swinging ear or a cheek shades the body.
        float3 L=right*(-.47)+float3(0,.74,0)+ray*.48;
        float casting=1.;
        for(int i=1;i<=4;i++) {
            float span=float(i*i)*.89+1.;
            float d=shadeField(p+normal*.25+span*L,b,k);
            casting=min(casting,2.2*d/span);
        }
        light*=mix(float3(.91,.85,.87),float3(1),smoothstep(-.32,.36,casting));
        float farPaw=soft(dot(p,ray)+.6,1.65)*soft(f.leg-rest-.31,.52);
        light*=mix(float3(1),float3(.72,.62,.68),farPaw);
        float rim=1.-smoothstep(.03,.55,n.z);
        color=color*light+float3(.092,.063,.054)*(1.-fill)*saturate(-n.y);
        color+=float3(.091,.083,.060)*smoothstep(.62,1.,ndl);
        color=mix(color,color*float3(.91,.81,.83),rim*.82);
        color+=float3(.13,.112,.06)*rim*key;
        float glint=soft(length(n.xy-float2(-.28,.43))-.209,aa/(dog?3.5:2.3));
        color=mix(color,float3(1.,1.,.985),.91*glint*onNose);

        float open=saturate(k.mood.x);
        float2 lip=mouthUV(q,k);
        float mouth=soft(f.mouth-.052,aa*.48)*soft(f.head-rest-.17,aa);
        float tongue=soft(length((lip-float2(0,-1.20-2.04*open))*float2(2.58,1.))-1.88,aa)*smoothstep(.17,.56,open);
        color=mix(color,mix(swatch(0x4c1b27),swatch(0xff7c79),tongue),mouth);
        float eye=soft(f.eye-rest,aa*.84);
        float side=q.z<0?-1.:1.;
        float3 axis=k.side.xyz*.886*side-k.forward.xyz*.465;
        color=mix(color,eyeColor(q,k,aa,clamp(dot(axis,right)*1.36,-1.,1.)),eye);
        return saturate(color);
    }

    fragment float4 draw(float4 pixel [[position]],constant float4 &info [[buffer(0)]],
                         constant Bone *b [[buffer(1)]],constant float4 &face [[buffer(2)]],
                         constant float4 &paint [[buffer(3)]],constant Skull &k [[buffer(4)]]) {
        float px=1.0/info.y,aa=px*.76;
        float2 xy=float2(pixel.x*px-info.z,info.w-pixel.y*px);
        float3 ray=float3(face.y,0,face.x);
        float3 origin=float3(xy.x*face.x,xy.y,-xy.x*face.y);
        // Contact under each paw, and a wide faint pool under the body.
        float ground=0;
        if(xy.y<7) {
            float clear=1;
            for(int j=2;j<12;j+=3) {
                float3 a=b[j].a.xyz;
                float2 s=xy-float2((a.x+1.4)*face.x-a.z*face.y,.1-.10*a.z*face.x);
                float lift=max(0.,a.y-b[j].a.w);
                clear*=1-.42/(1+.5*lift)*exp(-.045*s.x*s.x-1.1*s.y*s.y);
            }
            float3 mid=b[12].b.xyz;
            float2 s=xy-float2(mid.x*face.x-mid.z*face.y,-.6);
            float reach=mix(9.,.5*(b[13].b.x-b[12].a.x)+8.,abs(face.x));
            clear*=1-.20*exp(-1.6*s.x*s.x/(reach*reach)-.20*s.y*s.y);
            ground=(1-clear)*smoothstep(-8.8,-5.,xy.y);
        }
        float4 result=float4(0,0,0,ground);
        float range=22.0+42*abs(face.y);
        // A ray that grazes an ear or a cheek keeps that near miss, then goes
        // on. The two surfaces blend, so inner contours are smooth as well.
        float z=range,last=99,graze=99,shelf=-99;
        float3 rim=0,pos=0;
        bool hit=false;
        // Seen from the front, a ray can skim the whole length of a dachshund.
        // A fixed bound compiles to twice the speed of one that varies.
        for(int i=0;i<184;i++) {
            pos=origin+ray*z;
            float d=field(pos,b,k);
            if(d<.02){hit=true;break;}
            if(d>last && last<min(1.4*px,graze) && (graze>9||z>shelf-7.)) {
                graze=last;rim=pos+ray*max(last*.93,.07);
                if(shelf<-90)shelf=z;
            }
            last=d;
            z-=max(d*.93,.07);
            if(z<-range)break;
        }
        // Stretched shapes report stretched distances. Measure the true one.
        if(graze<9) {
            float2 e=float2(.5*px,-.5*px);
            float3 slope=0;
            for(int i=0;i<4;i++) {
                float3 o=i==0?e.xyy:i==1?e.yyx:i==2?e.yxy:e.xxx;
                slope+=o*field(rim+o,b,k);
            }
            graze*=clamp(px*px/max(length(slope),1e-4),.6,2.2);
        }
        float over=soft(graze-.42*px,px*.58);
        for(int i=0;i<2;i++) {
            if(i==0?!hit||over>=.98:over<=.004)continue;
            float4 c=float4(shadeAt(i==0?pos:rim,ray,face,paint,b,k,aa),1);
            result=i==0?c:mix(result,c,over);
        }
        return result;
    }
    """#
}
