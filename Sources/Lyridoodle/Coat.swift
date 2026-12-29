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
        f.body=join(rod(p,b[12]),rod(p,b[13]),2.8);
        f.leg=50;
        if(p.y<29){
            for(int i=0;i<12;i+=3) {
                if(abs(p.x-b[i].a.x)>20)continue;
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.6);
                f.leg=min(f.leg,join(leg,rod(p,b[i+2]),1.25));
            }
        }
        f.body=join(f.body,f.leg,2.8);
        f.head=ball(p,b[14].b);
        float neck=stroke(p,b[14].a,float4(b[14].b.xyz,8.15));
        f.body=join(f.body,neck,3.8);
        float3 cheek=b[14].b.xyz+float3(2.8,-2.05,0.0);
        f.head=join(f.head,stroke(p,float4(cheek,dog?9.3:8.35),
                  float4(b[15].b.xyz,dog?3.0:2.0)),2.55);
        if(!dog) {
            float3 q=h;q.z=abs(q.z);
            f.head=join(f.head,stroke(q,float4(-4,-2,3.0,6.45),float4(-12.6,-2.1,4,0.6)),1.9);
        }
        f.tip=ball(p,b[15].b);
        f.ear=40;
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
        float trunk=join(f.body,f.tail,dog?3.2:2.2);
        float face=join(f.head,f.ear,dog?0.38:1.28);
        return min(join(trunk,face,1.85),f.tip);
    }
    float field(float3 p,constant Bone *b,bool dog) {return shape(sampleAt(p,b,dog),dog);}
    constant float3 cocoa=float3(0.215,0.064,0.025);
    constant float3 cream=float3(1.0,0.924,0.759);
    constant float3 amber=float3(1,0.718,0.151);
    constant float3 russet=float3(0.70,0.285,0.117);
    constant float3 copper=float3(1.0,0.497,0.113);

    float3 expression(float3 base, float2 h, float2 m, float open, float hold, bool dog, float aa, float3 paint) {
        // A warm iris with a crescent of sclera and two reflected lights.
        float2 q=h-(dog?float2(3.05,2.39):float2(2.54,1.04));
        float radius=dog?5.05:4.62;
        float smile=0.12*q.x*q.x;
        float lid=abs(q.y+smile-0.28)-0.63;
        float2 e=q/float2(1.0,0.035+0.99*open);
        float r=length(e);
        float2 g=e-float2(0.67,0.87);
        float3 brown=mix(float3(0.58,0.223,0.068),float3(0.15,0.035,0.01),smoothstep(-radius,0.1,g.y));
        float3 eye=mix(cream,brown,soft(length(g)-radius*0.84,aa));
        eye=mix(eye,cocoa,soft(radius-0.66-r,aa));
        eye=mix(eye,paint,soft(length(g-float2(-1.65,1.25))-1.31,aa));
        eye=mix(eye,float3(1.0),soft(length(g-float2(1.75,2.1))-0.56,aa));
        float roundEye=soft(r-radius,aa);
        float squint=soft(lid,aa)*soft(abs(q.x)-3.35,aa);
        base=mix(base,cocoa,squint*(1-smoothstep(0.10,0.5,open)));
        base=mix(base,eye,roundEye*smoothstep(0.08,0.38,open));

        float hw=dog?2.9:2.34;
        float hh=dog?1.65+1.02*hold:0.69;
        m.y-=0.13*m.x*m.x;
        float mouth=(length(m/float2(hw,hh))-1.0)*hh;
        float3 color=mix(cocoa,float3(1.0,0.415,0.323),dog?soft(length((m+float2(0,hh*0.53))*float2(0.72,1.3))-1.05,aa):0.0);
        return mix(base,color,soft(mouth,aa));
    }

    fragment float4 draw(float4 pixel [[position]],constant float4 &info [[buffer(0)]],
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
        float outline=soft(nearest-1.08,aa);
        float coverage=nearest<0.025 ? 1.0 : soft(nearest-0.42*px,px*0.58);
        float4 result=float4(cocoa*outline,outline+(1-outline)*ground);
        if(coverage<0.001)return result;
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
        float3 wood=mix(amber,float3(1,0.57,0.048),smoothstep(0.22,0.75,-n.y)*0.55);
        float ridge=sin(0.62*p.x)*0.83+0.44*cos(1.24*p.x);
        float rootX=b[12].a.x;
        float arch=p.y+ridge+0.012*pow(abs(p.x-rootX),1.5);
        float3 body=dog?mix(wood,russet,smoothstep(16.55,17.15,arch)):copper;
        float bib=p.x-b[13].b.x-2.45+0.028*(p.y-13)*(p.y-13)+0.48*sin(1.2*p.y);
        body=mix(body,cream,smoothstep(-0.4,0.4,bib));
        if(!dog) body=mix(body,cream,soft(p.y-8.9+0.035*p.x*p.x,0.4));
        float socks=soft(f.leg-f.body-0.42,0.4)*soft(p.y-6.22+0.45*ridge,0.48);
        body=mix(body,float3(0.52,0.209,0.105),socks);
        float3 tail=coat;
        float gloss=0;
        bool ear=f.ear < min(f.head,f.body);
        bool head=f.head < min(f.body,f.tail);
        bool tip=f.tip<0.1;
        if(p.x < rootX+2.0 && !head) {
            float2 q=p.xy-b[22].b.xy;
            if(dog) {
                float along=dot(q,normalize(b[22].b.xy-b[21].a.xy));
                tail=mix(amber,russet,smoothstep(-16.0,-14.5,along));
                if(along > -8.2) {
                    float metal=0.83+0.095*sin(q.x*1.35)+0.10*n.z;
                    tail=mix(float3(metal,metal*0.952,metal*0.93),float3(1.0,0.435,0.543),smoothstep(-2.48,-2.05,along));
                    tail*=1-0.41*soft(min(abs(along+2.32),abs(along+8.1))-0.42,aa);
                    gloss=0.39;
                }
            }else{
                float v=q.y+0.86*sin(q.x*1.08)+0.025*q.x*q.x;
                tail=mix(copper,cream,smoothstep(-16.5,-15.95,v));
                tail=mix(tail,paint.rgb,smoothstep(-8.8,-8.2,v));
                gloss=0.32*smoothstep(-8.8,-8.2,v);
            }
            float amount=(1-socks)*(dog?smoothstep(1.5,9.5,rootX-p.x):smoothstep(0.0,7.0,rootX-p.x));
            body=mix(body,tail,amount);
            gloss*=amount;
        }
        if(head) {
            float boundary=local.y+2.4-0.84*max(local.x-3.0,0.0)+0.014*local.x*local.x;
            if(!dog)boundary=local.y+2.10-0.57*max(local.x-2.5,0.0)+0.014*local.x*local.x;
            body=mix(cream,dog?russet:copper,smoothstep(-0.26,0.26,boundary));
            if(dog && local.x>8.0) {
               body=mix(body,float3(1.0,0.805,0.49),0.54*soft(abs(local.y+0.35)-0.28*(17.4-local.x),aa));
            }
        }
        if(ear) {
            Bone e=rod(p,b[24]) < rod(p,b[23]) ? b[24]:b[23];
            float2 q=p.xy-e.b.xy;
            if(dog){
                float dip=q.y+1.79+0.83*cos(q.x*1.31);
                body=mix(amber,russet,smoothstep(-0.3,0.3,dip));
            }else{
                float inner=abs(q.x+q.y*0.29)+0.46*q.y+0.66;
                body=mix(cream,float3(0.57,0.196,0.065),smoothstep(-0.27,0.3,inner));
            }
        }
        if(tip){body=dog?paint.rgb:cocoa;gloss=0.63;}
        float ambient=0.87+0.13*smoothstep(-0.55,0.7,light)+0.035*light;
        float rim=pow(saturate(1-n.z),2.0);
        float3 color=body*ambient+0.047*rim+0.061*pow(saturate(light),9.0);
        color*=mix(float3(0.82,0.68,0.59),float3(1.0),smoothstep(-0.97,0.32,n.y));
        color+=float3(0.055,0.034,0.01)*smoothstep(0.32,0.96,n.y);
        if(!ear && !head && p.y<5.2 && p.z>0) {
            for(int j=5;j<=11;j+=6){
                float2 toe=p.xy-b[j].a.xy;
                float dist=length(float2((abs(toe.x-1.25)-1.08)*1.9,(toe.y+0.85)));
                color=mix(color,cocoa,soft(dist-0.84,aa)*0.84);
            }
        }
        color+=gloss*pow(saturate(dot(n,normalize(float3(-0.28,0.49,0.83)))),26.0);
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
            color=expression(color,eyeLocal,smile,face.z,face.w,dog,aa,paint.rgb);
        }
        if(!ear && !tip)color*=1-0.18*exp(-max(f.ear,0.0)*0.78);
        if(!head && !ear)color*=1-0.14*exp(-max(f.head,0.0)*0.65);
        color*=1-0.24*soft(p.y-9.3,2.9)*soft(p.z,1.8);
        float line=soft(n.z-0.31,0.125);
        if(ear && dog)line=max(line,soft(f.head-0.72,0.43)*0.95);
        if(!ear && f.ear<1.2 && dog) line=max(line,soft(f.ear-0.56,0.39)*0.94);
        color=mix(color,cocoa,line*0.79);
        return mix(result,float4(color,1),coverage);
    }
    """#
}
