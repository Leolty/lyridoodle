extension Painter {
  static let shader = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a,b; };
    vertex float4 tileVertex(uint i [[vertex_id]]) {
      return float4(i==1 ? 3 : -1,i==2 ? 3 : -1,0,1);
    }
    float join(float a,float b,float w) {
        float f = saturate(0.5+0.5*(b-a)/w);
        return mix(b,a,f)-w*f*(1-f);
    }
    float stroke(float3 p, float4 a, float4 b) {
        float3 v=b.xyz-a.xyz, q=p-a.xyz;
        float d=b.w-a.w, k=dot(v,v);
        float t=dot(q,v)/max(k,0.001);
        float side=length(q-v*t);
        t=saturate(t+d*side*rsqrt(max(0.001,k*(k-d*d))));
        return length(q-t*v)-mix(a.w,b.w,t);
    }
    float rod(float3 p,Bone b) {return stroke(p,b.a,b.b);}
    float ball(float3 p,float4 b) {return length(p-b.xyz)-b.w;}
    float soft(float x,float w) {return 1.0-smoothstep(-w,w,x);}
    float2 rotateIn(float2 p,float2 i) { return float2(dot(i,p),dot(float2(-i.y,i.x),p)); }

    struct Field {float body,head,ear,tail,leg,tip;};
    Field sampleAt(float3 p,constant Bone *b,bool dog) {
        Field f;
        float3 h=p-b[14].b.xyz;
        // Bury the bone joints under a continuous curved back.
        float t=saturate((p.x-b[12].a.x)/(b[13].b.x-b[12].a.x));
        float3 spine=p;
        float arch=4.0*t*(1-t);
        spine.y+=arch*(mix(b[12].a.y,b[13].b.y,0.5)-b[12].b.y)*0.67;
        f.body=stroke(spine,b[12].a,b[13].b)+arch*(dog?0.92:-0.32);
        f.leg=50;
        if(p.y<29){
            for(int i=0;i<12;i+=3) {
                if(abs(p.x-b[i].a.x)>20)continue;
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.6);
                f.leg=min(f.leg,join(leg,rod(p,b[i+2]),1.25));
            }
        }
        f.body=join(f.body,f.leg,2.64);
        f.head=ball(p,b[14].b);
        float neck=stroke(p,b[14].a,float4(b[14].b.xyz,8.15));
        f.body=join(f.body,neck,5.0);
        float3 cheek=b[14].b.xyz+float3(2.8,-2.05,0.0);
        f.head=join(f.head,stroke(p,float4(cheek,dog?9.25:8.5),
                  float4(b[15].b.xyz,dog?2.85:1.85)),2.55);
        if(!dog) {
            float3 q=h;q.z=abs(q.z);
            f.head=join(f.head,stroke(q,float4(-4,-2,3.0,6.45),float4(-12.35,-2.2,4,0.8)),2.45);
        }
        f.tip=ball(p,b[15].b);
        f.ear=120;
        for(int i=23;i<25;i++) {
            Bone e=b[i];
            if(dog){
                float3 q=p;
                float t=saturate((e.a.y-p.y)/(e.a.y-e.b.y));
                q.x-=sin(t*3.14159)*0.9;
                q.z=e.b.z+(p.z-e.b.z)*1.42;
                e.a.z=e.b.z+(e.a.z-e.b.z)*1.42;
                f.ear=min(f.ear,rod(q,e)*0.74);
            }else{
                float3 q=p;
                q.x += 0.34*sin(3.14*saturate((p.y-e.a.y)/(e.b.y-e.a.y)));
                f.ear=min(f.ear,rod(q,e));
            }
        }
        f.tail=40;
        if(p.x < 6) {
            for(int i=16;i<23;i++){
                float d=rod(p,b[i]);
                f.tail=join(f.tail,d,dog?0.82:1.52);
            }
        }
        return f;
    }
    float shape(Field f, bool dog){
        float trunk=join(f.body,f.tail,dog?4.8:1.65);
        float face=join(f.head,f.ear,dog?0.38:1.28);
        return min(join(trunk,face,1.85),f.tip);
    }
    float field(float3 p,constant Bone *b,bool dog) {return shape(sampleAt(p,b,dog),dog);}
    constant float3 cocoa=float3(0.147,0.065,0.053);
    constant float3 cream=float3(1.0,0.901,0.754);
    constant float3 amber=float3(0.996,0.676,0.191);
    constant float3 russet=float3(0.714,0.338,0.171);
    constant float3 copper=float3(0.978,0.477,0.179);

    float3 expression(float3 base, float2 h, float2 m, float open, float hold, bool dog, float aa, float4 paint) {
        // A warm iris with a crescent of sclera and two reflected lights.
        float2 q=h-(dog?float2(3.05,2.39):float2(2.54,1.04));
        float radius=dog?4.68:4.3;
        float lid=abs(q.y+0.132*q.x*q.x-0.54)-0.54;
        // The upper and lower lids travel over the eye without squashing its reflections.
        float2 e=q;
        float closing=1.-open;
        float lidCurve=q.y+closing*(.107*q.x*q.x-.74);
        float eyelid=soft(abs(lidCurve)+.115*q.x*q.x*closing-radius*open,aa);
        float r=length(e);
        float2 g=(e-float2(0.41-1.14*paint.w,0.52+0.36*paint.w))/radius;
        float d=length(g);
        float3 iris=mix(float3(0.122,0.057,0.044),float3(0.69,0.336,0.119),
             smoothstep(0.44,0.85,d)*saturate(-g.y+0.3));
        iris*=1-0.53*smoothstep(0.77,0.95,d);
        float3 eye=mix(float3(0.91,0.817,0.67),iris,soft(d-0.94,aa/radius));
        eye=mix(eye,float3(0.056,0.028,0.032),soft(d-0.638,aa/radius));
        float haze=exp(-5.0*(g.y-0.51)*(g.y-0.51))*soft(d-0.81,0.15);
        eye+=float3(0.117,0.152,0.192)*haze;
        eye=mix(eye,cocoa,soft(radius-0.39-r,aa*0.91));
        eye+=0.51*paint.rgb*soft(length(g-float2(-0.28,0.35))-0.266,aa/radius*2.0);
        eye=mix(eye,float3(1.0),soft(length(g-float2(-0.29,0.411))-0.19,aa/radius));
        eye+=0.86*soft(length(g-float2(0.33,-0.32))-0.08,aa/radius);
        float roundEye=soft(r-radius,aa)*eyelid;
        float squint=soft(lid,aa)*soft(abs(q.x)-3.35,aa);
        base*=1-0.36*exp(-0.5*max(r-radius,0.0))*open*eyelid;
        base=mix(base,cocoa,squint*(1-smoothstep(0.13,0.48,open)));
        base=mix(base,eye,roundEye*smoothstep(0.08,0.38,open));

        float hw=dog?2.66:2.30;
        float hh=dog?0.89+1.5*hold:0.48;
        m.y-=0.13*m.x*m.x;
        float mouth=(length(m/float2(hw,hh))-1.0)*hh;
        float3 color=mix(cocoa,float3(1.0,0.395,0.351),dog?soft(length((m+float2(0,hh*0.53))*float2(0.72,1.3))-1.05,aa):0.0);
        return mix(base,color,soft(mouth,aa));
    }

    struct Hit {float4 rgba [[color(0)]]; float4 fibers [[color(1)]];};
    fragment Hit draw(float4 pixel [[position]],constant float4 &info [[buffer(0)]],
                         constant Bone *b [[buffer(1)]],constant float4 &face [[buffer(2)]],
                         constant float4 &paint [[buffer(3)]]) {
        bool dog=info.x>0;
        float px=1.0/info.y, aa=px*0.76;
        float2 xy=float2(pixel.x*px-info.z,info.w-pixel.y*px);
        float3 ray=float3(face.y,0,face.x);
        float3 origin=float3(xy.x*face.x,xy.y,-xy.x*face.y);
        float ground=0.0;
        if(xy.y<6) {
            for(int j=2;j<12;j+=3) {
                float3 a=b[j].a.xyz;
                float2 s=xy-float2(a.x*face.x-a.z*face.y,a.y-2.84);
                ground=max(ground,0.30*exp(-0.03*s.x*s.x-0.62*s.y*s.y));
            }
        }
        float range=18.0+42*abs(face.y);
        float nearest=99,z=range;
        float3 p=origin;
        for(int i=0;i<48;i++) {
            float3 pos=origin+ray*z;
            float d=field(pos,b,dog);
            if(d<nearest){nearest=d;p=pos;}
            if(d<0.009)break;
            z-=max(d*0.94,0.048);
            if(z < -range)break;
        }

        float coverage=nearest<0.025 ? 1.0 : soft(nearest-0.42*px,px*0.58);
        float4 result=float4(0,0,0,ground);
        if(coverage<0.001)return {result,float4(0)};
        float3 dx=float3(0.12,0,0);
        float3 normal=normalize(float3(field(p+dx,b,dog)-field(p-dx,b,dog),
                                       field(p+dx.yxz,b,dog)-field(p-dx.yxz,b,dog),
                                       field(p+dx.zyx,b,dog)-field(p-dx.zyx,b,dog)));
        Field f=sampleAt(p,b,dog);
        float3 n=float3(normal.x*face.x-normal.z*face.y,normal.y,dot(normal,ray));
        float light=dot(n,normalize(float3(-0.4,0.74,0.74)));
        float3 h=p-b[14].b.xyz;
        float2 forward=normalize(b[15].b.xy-b[14].b.xy);
        float2 local=rotateIn(h.xy,forward);
        float3 coat=dog?amber:copper;
        float3 wood=amber;
        float rootX=b[12].a.x;
        float back=0.032*pow(abs(p.x-0.5*(rootX+b[13].b.x)),1.7);
        float3 body=dog?mix(wood,russet,smoothstep(15.2,20.8,p.y+back)):copper;
        float bib=p.x-b[13].b.x+0.022*(p.y-13)*(p.y-13);
        body=mix(body,cream,smoothstep(-1.8,2.6,bib));
        if(!dog) body=mix(body,cream,soft(p.y-8.9+0.035*p.x*p.x,1.15));
        float socks=soft(f.leg-f.body-0.38,0.48)*soft(p.y-6.85,1.56);
        body=mix(body,float3(0.456,0.18,0.089),socks);
        float3 tail=coat;
        float gloss=0;
        bool ear=f.ear < min(f.tail,min(f.head,f.body));
        bool head=f.head < min(f.body,f.tail);
        bool tip=f.tip<0.1;
        if(p.x < rootX+2.0 && !head) {
            float2 q=p.xy-b[22].b.xy;
            if(dog) {
                float along=dot(q,normalize(b[22].b.xy-b[21].a.xy));
                tail=mix(amber,russet,smoothstep(-18.0,-11.5,along));
                if(along > -8.2) {
                    float metal=0.73+0.17*sin(q.x*1.31)+0.115*n.z;
                    metal+=.10*sin(along*4.7);
                    tail=mix(float3(metal,metal*0.952,metal*0.93),float3(.98,0.334,0.449),smoothstep(-2.48,-2.05,along));
                    tail*=1-0.41*soft(min(abs(along+2.32),abs(along+8.1))-0.42,aa);
                    gloss=0.39;
                }
            }else{
                float v=q.y+0.89*sin(q.x*0.53)+0.022*q.x*q.x;
                float bristles=sin(3.43*q.x-1.65*q.y+.071*q.y*q.y);
                v+=bristles*.5;
                tail=mix(copper,cream,smoothstep(-21.8,-14.0,v));
                tail=mix(tail,paint.rgb*(.92+.08*bristles),smoothstep(-9.7,-7.0,v));
                gloss=0.48*smoothstep(-9.3,-7.5,v);
            }
            float amount=(1-socks)*(dog?smoothstep(1.5,9.5,rootX-p.x):smoothstep(0.0,7.0,rootX-p.x));
            body=mix(body,tail,amount);
            gloss*=amount;
        }
        if(f.head < 2.1 && p.x>rootX) {
            float boundary=local.y+2.4-0.84*max(local.x-3.0,0.0)+0.014*local.x*local.x;
            if(!dog)boundary=local.y+2.10-0.57*max(local.x-2.5,0.0)+0.014*local.x*local.x;
            body=mix(body,mix(cream,dog?russet:copper,smoothstep(-.75,.75,boundary)),soft(f.head-f.body,2.6));
            if(dog && local.x>8.0) {
               body=mix(body,float3(1.0,0.805,0.49),0.18*soft(abs(local.y+0.35)-0.28*(17.4-local.x),aa));
            }
        }
        if(ear) {
            Bone e=rod(p,b[24]) < rod(p,b[23]) ? b[24]:b[23];
            float2 q=p.xy-e.b.xy;
            if(dog){
                float dip=q.y+3.2+0.26*cos(q.x*0.97);
                body=mix(float3(.91,.56,.24),float3(.44,.167,.093),smoothstep(-3.4,1.54,dip));
            }else{
                float inner=abs(q.x+q.y*0.29)+0.46*q.y+0.66;
                body=mix(float3(1.0,.715,.54),mix(cocoa,copper,soft(q.y+4.7,3.1)),smoothstep(-1.2,0.52,inner));
            }
        }
        if(tip){body=dog?paint.rgb:cocoa;gloss=0.63;}
        // Broad warm key, cool sky fill, bounce from the Dock and a
        // velvet edge light. The visible contour belongs to the material.
        float lambert=0.5+0.5*light;
        float facing=saturate(n.z);
        float velvet=pow(1.0-facing,2.6);
        float3 color=body*mix(float3(0.52,0.35,0.33),float3(1.11,1.12,1.10),smoothstep(.03,1.05,lambert));
        float ao=1;
        if(!ear)ao-=.27*exp(-max(f.ear,0.0)*0.46);
        if(!head && !ear)ao-=.22*exp(-max(f.head,0.0)*.37);
        if(!head && !ear && !tip)ao-=.27*soft(p.y-10.5,3.2)*soft(p.z,1.7);
        color*=ao;
        float under=smoothstep(0.51,0.96,-n.y);
        color+=body*under*float3(.175,.105,.08);
        color+=float3(.255,.288,.32)*velvet*(.39+.65*saturate(n.y+.26));
        color+=float3(.108,.085,.054)*pow(saturate(dot(n,normalize(float3(.32,.89,.21)))),4.0);
        color+=gloss*pow(saturate(dot(n,normalize(float3(-0.28,0.49,0.83)))),28.0);
        if(tip)color+=.37*smoothstep(.92,.99,dot(n,normalize(float3(-.35,.58,.74))));
        // The shorter hair below the eye shows a little warm skin.
        if(head && !tip && !ear) {
            float2 blush=(local-float2(.9,-3.4))*float2(.36,.64);
            color=mix(color,float3(1.,.44,.346),.41*exp(-dot(blush,blush)));
            float2 brow=local-(dog?float2(1.24,8.39):float2(1.48,6.52));
            brow.y+=brow.x*.18;
            color=mix(color,cream,.74*soft(length(brow*float2(.51,1.2))-.91,.48));
        }
        float fuzz=gloss>0.07 ? 0 : coverage;
        float2 comb=float2(-0.75*face.x,-0.52);
        float strand=dog?1.12:1.65;
        if(f.leg<0.2 && p.y<10){comb=float2(0.23*face.x,-1);strand=.83;}
        if(f.tail<f.body && !ear) {
            comb=float2((dog?-0.25:smoothstep(14.,31.,p.y)*1.84-0.88)*face.x,smoothstep(7.,19.,p.y));
            strand=dog?.9:2.55;
        }
        if(ear) {comb=dog?float2(-0.38*face.x,-1):float2(-0.24*face.x,1);strand=dog?1.6:.94;}
        if(head && !tip && !ear) {
            // Eyes wrap around either cheek. There is only one smile,
            // following the muzzle on the way through a front-facing pose.
            float facing=smoothstep(0.44,1.0,face.y);
            float2 sp=float2(dot(h,float3(face.x,0,-face.y)),h.y);
            float2 eyeLocal=local;
            if(face.y>0.04) {
                float2 anchor=dog?float2(3.05,2.39):float2(2.54,1.04);
                float2 pos=float2((anchor.x*forward.x-anchor.y*forward.y)*face.x,dot(anchor.yx,forward));
                float side=face.x<0.0?-1.0:1.0;
                float2 rel=sp-pos;
                float offset=face.y*mix(dog?10.2:9.45,6.3,facing);
                float farSide=smoothstep(0.82,0.99,face.y);
                if(rel.x*side>0 && farSide>0.001) {
                    rel.x=(rel.x*side-offset)/farSide;
                }else{
                    rel.x=(rel.x*side+offset)/mix(1.0,0.84,facing);
                }
                eyeLocal=mix(local,anchor+rotateIn(rel,normalize(float2(1.0,forward.y*abs(face.x)))),smoothstep(0.04,0.41,face.y));
            }
            float2 mark=dog?float2(10.05,-4.97):float2(8.45,-3.87);
            float2 smile=local-mark;
            // Blend in one camera chart, with the mouth centre behind the nose.
            if(face.y>0.18) {
              float2 axis=normalize(float2(1.0,forward.y*face.x));
              float2 pivot=float2((mark.x*forward.x-mark.y*forward.y)*face.x,
                                  mix(dot(forward,mark.yx),-4.6,facing));
              float2 projected=rotateIn(sp-pivot,axis);
              smile=mix(float2(smile.x*(face.x>0 ? 1:-1),smile.y),projected,smoothstep(0.18,0.64,face.y));
            }
            float2 toEye=eyeLocal-(dog?float2(3.05,2.39):float2(2.54,1.04));
            fuzz*=smoothstep(4.75,6.15,length(toEye*float2(1,2-face.z)))*smoothstep(1.2,3.93,length(smile*float2(.82,1.61)));
            strand=(dog?.89:1.36)*smoothstep(0.0,5.,f.tip);
            comb=float2(-.85*face.x,local.y*.12);
            color=expression(color,eyeLocal,smile,face.z,face.w,dog,aa,paint);
        }
        float2 groom = n.xy*1.12+comb*(.62+.65*facing);
        return {mix(result,float4(color,1),coverage),float4(groom*strand,dot(p,ray),fuzz)};
    }
    """#
}
