extension Painter {
  static let shader = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a,b; };
    // Everything about the head arrives in skull space, ready to use.
    struct Skull { float4 forward,up,side,mood,ear[4],fold[2]; };
    // One pipeline per animal, so neither pays for the other.
    constant bool dog [[function_constant(0)]];
    vertex float4 tileVertex(uint i [[vertex_id]]) {
      return float4(i==1 ? 3 : -1,i==2 ? 3 : -1,0,1);
    }
    float join(float a,float b,float w) {
        float f = saturate(0.5+0.5*(b-a)/w);
        return mix(b,a,f)-w*f*(1-f);
    }
    float carve(float a,float b,float w) {return -join(-a,b,w);}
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
    // A row of rounded lobes with little points between them.
    float lobes(float x) {return sqrt(abs(cos(3.14159*x))+.02);}

    // Nose, crown, cheek.
    float3 faceSpace(float3 p,constant Bone *b,constant Skull &k) {
        p-=b[15].a.xyz;
        return float3(dot(p,k.forward.xyz),dot(p,k.up.xyz),dot(p,k.side.xyz));
    }
    float3 eyeAt() {return dog?float3(5.9,1.75,7.15):float3(5.3,1.5,7.2);}

    float headAt(float3 q,float4 mood) {
        float3 m=float3(q.xy,abs(q.z));
        float d;
        if(dog) {
            d=ball(m,float4(0,0,0,10.1));
            d=join(d,ball(m,float4(2.6,-4.0,3.1,6.0)),2.6);
            d=join(d,stroke(q,float4(6.0,-1.9,0,7.0),float4(16.2,0,0,3.36)),3.0);
            d=join(d,stroke(q,float4(5.0,-4.0-.7*mood.x,0,5.2),float4(10.1,-3.6-1.5*mood.x,0,4.35)),2.0);
        } else {
            d=length(m*float3(1,1.04,.95))-9.7;
            d=join(d,ball(m,float4(2.0,-3.3,4.4,5.7)),2.4);
            d=join(d,stroke(m,float4(-1.2,-3.5,7.2,4.0),float4(-7.0,-4.0,10.3,.7)),1.5);
            d=join(d,stroke(q,float4(5.0,-2.6,0,5.2),float4(10.9,-.8,0,2.6)),3.0);
        }
        if(dog)d=join(d,ball(q,float4(16.6,0,0,3.4)),.7);
        // The eyes sit on the skull as shallow domes.
        return join(d,ball(m,float4(eyeAt()*.71,dog?5.5:5.2)),.5);
    }
    float earAt(float3 q,int i,constant Skull &k) {
        float4 s=k.ear[2*i],e=k.ear[2*i+1];
        float3 o=k.fold[i].xyz;
        float3 v=e.xyz-s.xyz;
        float t=saturate(dot(q-s.xyz,v)/dot(v,v));
        float across=dot(q-mix(s.xyz,e.xyz,t),o);
        if(dog) {
            // A long soft leaf, thin through and bowed a little.
            q+=o*across*.55;
            return stroke(q,s,e)*.70;
        }
        q+=o*across*.34;
        float d=stroke(q,s,e)*.78;
        float4 cup=float4(s.xyz+o*4.2-v*.02,s.w*.80);
        return carve(d,stroke(q,cup,float4(s.xyz+v*.80+o*2.1,.5)),.7);
    }

    struct Field {float body,head,ear,tail,leg,paw,tip,along,lift;int side;};
    Field sampleAt(float3 p,constant Bone *b,constant Skull &k) {
        Field f;
        // Bury the bone joints under a continuous curved back.
        float t=saturate((p.x-b[12].a.x)/(b[13].b.x-b[12].a.x));
        float3 spine=p;
        float arch=4.0*t*(1-t);
        spine.y+=arch*(mix(b[12].a.y,b[13].b.y,0.5)-b[12].b.y)*0.67;
        f.body=stroke(spine,b[12].a,b[13].b)+arch*(dog?0.55:-0.32);
        f.lift=spine.y-mix(b[12].a.y,b[13].b.y,t);
        f.along=b[12].a.x-p.x;
        f.leg=50;f.paw=50;
        if(p.y<22) {
            for(int i=0;i<12;i+=3) {
                // A ray along the body must not step over a leg or the tail.
                float away=abs(p.x-b[i].a.x)-17.;
                if(away>8.){f.leg=min(f.leg,away);continue;}
                float foot=rod(p,b[i+2]);
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.6);
                f.leg=min(f.leg,join(leg,foot,1.25));
                f.paw=min(f.paw,foot);
            }
        }
        f.body=join(f.body,f.leg,2.2);
        f.body=join(f.body,rod(p,b[14]),5.0);
        float3 q=faceSpace(p,b,k);
        f.head=headAt(q,k.mood);
        f.tip=dog?50:ball(p,b[15].b);
        float e0=earAt(q,0,k),e1=earAt(q,1,k);
        f.ear=min(e0,e1);
        f.side=e1<e0;
        f.tail=p.x-b[16].a.x-7.;
        if(f.tail<11.) {
            f.tail=40;
            for(int i=16;i<23;i++)f.tail=join(f.tail,rod(p,b[i]),dog?0.82:1.52);
        }
        return f;
    }
    float shape(Field f){
        float trunk=join(f.body,f.tail,dog?4.8:3.2);
        return min(join(join(trunk,f.head,1.6),f.ear,dog?0.4:1.1),f.tip);
    }
    float field(float3 p,constant Bone *b,constant Skull &k) {return shape(sampleAt(p,b,k));}

    // Where a point sits on the tail: how far along it, and which side.
    float2 tailAt(float2 p,constant Bone *b) {
        float best=1e5;
        float2 found=0;
        for(int i=16;i<23;i++) {
            float2 s=b[i].a.xy,v=b[i].b.xy-s;
            float raw=dot(p-s,v)/dot(v,v);
            float t=clamp(raw,i==16?-9.:0.,i==22?9.:1.);
            float2 o=p-s-v*t;
            float d=dot(o,o);
            if(d<best) {
                best=d;
                float2 n=normalize(v);
                found=float2((float(i-16)+t)/7.,dot(o,float2(n.y,-n.x)));
            }
        }
        return found;
    }

    constant float3 cocoa=float3(.204,.078,.055);
    constant float3 cream=float3(1.0,.927,.785);
    constant float3 amber=float3(1.0,.735,.205);
    constant float3 russet=float3(.640,.300,.165);
    constant float3 bark=float3(.505,.225,.140);
    constant float3 copper=float3(1.0,.555,.165);
    constant float3 ember=float3(.905,.405,.105);

    // q is in skull space, so an eye or a lip can only be where the head has one.
    float3 expression(float3 base,float3 q,float open,float aa,float4 paint,float4 mood,float3 view) {
        // Each eye is a disc on its own side of the skull. d.x runs to the nose.
        float3 out=normalize(eyeAt());
        float3 m=float3(q.xy,abs(q.z))-eyeAt();
        float3 front=normalize(cross(float3(0,1,0),out));
        float2 d=float2(dot(m,front),dot(m,cross(out,front)));
        // An eye that has rounded the bridge is gone, not a dark sliver on it.
        float near=step(-2.6,dot(m,out))*smoothstep(-.04,.16,dot(out*float3(1,1,q.z<0?-1:1),view));
        float R=dog?4.8:4.5;
        float r=length(d);
        // Ahead to the word being written, or straight at us.
        float3 us=view*float3(1,1,q.z<0?-1:1);
        float2 gaze=mix(float2(.56,.44),float2(dot(us,front),dot(us,cross(out,front)))*1.6,mood.w);
        float2 g=(d-gaze)/R;
        float s=length(g);
        // A deep brown iris, lit from below, with a crescent of white behind it.
        float3 iris=mix(float3(.125,.050,.040),float3(.66,.33,.15),soft(g.y+.30+.5*g.x*g.x,.12)*smoothstep(.2,.5,s));
        float3 eye=mix(cream*1.03,iris,soft(s-.845,aa/R));
        eye=mix(eye,mix(paint.rgb,float3(1),.18),soft(length(g-float2(-.21,.31))-.31,aa/R));
        eye=mix(eye,float3(1),soft(length(g-float2(-.24,.36))-.215,aa/R));
        eye=mix(eye,float3(1),.85*soft(length(g-float2(.30,-.34))-.09,aa/R));
        eye=mix(eye,dog?cocoa:cocoa*1.35,soft(R-.38-r,aa));
        // The lids meet along a curve. Keep the corneal highlights round
        // while the upper lid lifts first, then open the lower arc.
        float bend=mix(-1.,1.,saturate(mood.z*3. + mood.w));
        float crease=d.y+.6-.9*bend+bend*.105*d.x*d.x;
        float opening=smoothstep(.28,.62,open);
        float2 aperture=float2(d.x,mix(crease,d.y,opening)/max(.04,opening));
        float lid=soft(length(aperture)-R,aa/max(.24,opening));
        float3 c=mix(base,eye,soft(r-R,aa)*lid*near*smoothstep(.08,.24,opening));
        // She does her lashes.
        if(!dog) {
            float2 l=d-float2(-3.7,2.3);
            l=float2(l.x*.83-l.y*.56,l.x*.56+l.y*.83);
            float lash=max(abs(l.y-.10*l.x*l.x)-.55*saturate(1+l.x/2.0),abs(l.x+.6)-1.4);
            c=mix(c,cocoa,soft(lash,aa)*near*open);
        }
        // Asleep the lashes rest. In a happy squint they arch.
        float arc=abs(crease)-.50;
        c=mix(c,cocoa,soft(arc,aa)*soft(abs(d.x)-3.4,aa)*near*(1-smoothstep(.09,.34,opening)));

        // The lips are a curved sheet cut through the muzzle. On a cone that
        // draws one line, from under the nose back along both cheeks.
        float w=q.z*q.z;
        float top=q.y-(dog?-5.81+.060*w+.00130*w*w:-4.81+.055*w+.0057*w*w);
        float reach=dog?4.93:4.18;
        float muzzle=smoothstep(4.7,5.6,q.x);
        // Thick in the middle, tapering into the corners.
        float ink=.43-.075*w/(reach*reach);
        float line=length(float2(top,max(0.,abs(q.z)-reach)))-max(.05,ink);
        float drop=(dog?3.62:0.)*mood.x;
        if(drop>.1) {
            float low=top+drop*saturate(1-w/(reach*reach));
            float3 inside=mix(float3(.40,.08,.08),float3(1.,.50,.48),soft(low-drop*.5,aa));
            float gap=max(max(top,-low),abs(q.z)-reach);
            c=mix(c,inside,soft(gap,aa)*muzzle);
            line=min(line,max(abs(low)-ink*.8,abs(q.z)-reach));
        }
        return mix(c,cocoa,soft(line,aa)*muzzle);
    }

    float3 earCoat(float3 q,float3 normal,Field f,constant Skull &k,float edge) {
        float4 s=k.ear[2*f.side],e=k.ear[2*f.side+1];
        float3 v=e.xyz-s.xyz,o=k.fold[f.side].xyz;
        float3 l=q-s.xyz;
        float len=length(v),down=dot(l,v)/len;
        float across=dot(l,normalize(cross(v,o)));
        if(dog)return mix(amber*float3(.97,.93,.8),bark,soft(down-len-2.2-1.4*lobes(across/4.1),edge));
        float inner=dot(normal,k.forward.xyz*o.x+k.up.xyz*o.y+k.side.xyz*o.z);
        float3 c=mix(copper,bark,soft(len*.42-down+.8*lobes(across/3.),edge));
        return mix(c,float3(1.,.87,.70),smoothstep(.30,.42,inner)*soft(down-len*.80,.4));
    }
    float3 headCoat(float3 q,float edge) {
        float w=abs(q.z);
        if(dog) {
            // A brown cap comes down around the eyes. The muzzle is bare wood.
            float cap=max(-(q.y+1.6),q.x-7.6-.10*w);
            cap=join(cap,length(float3(q.xy,w)-eyeAt())-6.0,1.5);
            return mix(cream,russet,soft(cap,edge));
        }
        float rise=max(q.x-6.,0.);
        float mask=q.y+2.2-.30*max(q.x-1.,0.)-.045*rise*rise+.10*w;
        return mix(copper,cream,soft(mask,edge));
    }
    // Returns the shine in w.
    float4 trunkCoat(float3 p,float3 n,Field f,constant Bone *b,float3 paint,float edge) {
        float3 body;
        float gloss=0;
        float2 t=tailAt(p.xy,b);
        float onTail=soft(f.tail-f.body,2.0)*step(p.x,b[12].a.x+4.);
        float lift=mix(f.lift,t.y,onTail);
        float2 chest=b[14].a.xy;
        float2 neck=normalize(b[14].b.xy-chest);
        // Below the throat line, ahead of the shoulder.
        float nape=dot(p.xy-chest,float2(-neck.y,neck.x));
        float shoulder=chest.x-p.x-.022*(p.y-13)*(p.y-13);
        float leg=soft(f.leg-f.body-.18,.07)*soft(p.y-9.6-.6*lobes(p.x/3.4),edge);
        if(dog) {
            float along=mix(f.along,t.x*27.,onTail);
            float back=lift-2.6+1.6*lobes(along/5.8);
            body=mix(russet,amber,soft(back,edge));
            float bib=max(shoulder+.8*lobes(p.y/4.),nape-2.2);
            body=mix(body,russet,soft(shoulder+1.,edge)*soft(2.2-nape,edge));
            body=mix(body,cream,soft(bib,edge)*(1-leg));
            if(onTail>.5) {
                float metal=.80+.10*sin(t.y*1.9)+.05*n.z;
                body=mix(body,float3(metal,metal*.975,metal*.95),soft(.700-t.x,edge/27.));
                body*=1-.30*soft(abs(abs(t.x-.775)-.03)-.008,edge/27.);
                body=mix(body,float3(1.,.485,.555),soft(.858-t.x,edge/27.));
                gloss=.45*smoothstep(.70,.72,t.x);
            }
        } else {
            body=mix(copper,ember,.6*soft(length(float2(f.along+7.,(lift-8.)*1.4))-6.2,edge));
            body=mix(body,cream,soft(lift+5.6+.5*max(f.along+5.,0.),edge)*(1-leg));
            body=mix(body,cream,soft(max(shoulder-1.2+1.3*lobes(p.y/4.2),nape-2.2),edge)*(1-leg));
            if(onTail>.01) {
                float wave=.055*lobes(t.y/5.4+.2)+.018*sin(t.y*.8);
                float3 tail=mix(copper,cream,soft(.545-wave*1.1-t.x,edge/40.));
                float wet=soft(.800-wave-t.x,edge/40.);
                tail=mix(tail,paint,wet);
                body=mix(body,tail,onTail);
                gloss=.55*wet;
            }
        }
        float sock=max(f.paw-1.0-.6*lobes(p.x/3.),f.leg-f.body-.5);
        return float4(mix(body,bark,soft(sock,edge)),gloss);
    }

    float contact(float d) {float x=saturate(1-d*.2);return x*x;}
    // Colour of the surface at p. Shapes that cross on the same pixel blend.
    float3 shadeAt(float3 p,float3 ray,constant float4 &face,constant float4 &paint,
                   constant Bone *b,constant Skull &k,float aa) {
        float2 e=float2(.1,-.1);
        float3 normal=normalize(e.xyy*field(p+e.xyy,b,k)+e.yyx*field(p+e.yyx,b,k)
                               +e.yxy*field(p+e.yxy,b,k)+e.xxx*field(p+e.xxx,b,k));
        Field f=sampleAt(p,b,k);
        float3 q=faceSpace(p,b,k);
        float3 n=float3(normal.x*face.x-normal.z*face.y,normal.y,dot(normal,ray));
        float edge=aa*1.15;
        float trunk=min(f.body,f.tail);
        float onEar=soft(f.ear-min(trunk,f.head),edge);
        float onHead=soft(f.head-trunk,edge)*(1-onEar);
        float onTip=dog ? soft(14.7+.03*q.z*q.z-q.x,edge)*step(f.head-.5,trunk) : soft(f.tip-min(min(f.head,f.ear),trunk),edge);
        float3 body=0;
        float gloss=0;
        if(onEar+onHead<.999) {
            float4 c=trunkCoat(p,n,f,b,paint.rgb,edge);
            body=c.rgb;gloss=c.w*(1-onEar-onHead);
        }
        if(onHead>.001)body=mix(body,headCoat(q,edge),onHead/max(1-onEar,.001));
        if(onEar>.001)body=mix(body,earCoat(q,normal,f,k,edge),onEar);
        body=mix(body,dog?paint.rgb:cocoa,onTip);
        gloss=mix(gloss,.9,onTip);

        // One warm key, a hue-shifted shade side and contact shadows where
        // forms meet. No fibres and no hard outline.
        float lit=dot(n,normalize(float3(-.22,.80,.56)));
        float ao=saturate(.32+.68*field(p+normal*2.2,b,k)/2.2)*saturate(.55+.45*field(p+normal*5.5,b,k)/5.5);
        float under=(1-onEar)*contact(f.ear);
        if(dog)ao*=1-.45*under;
        ao*=1-.30*(1-onEar)*(1-onTip)*smoothstep(-1.,3.,f.head-trunk)*contact(f.head);
        float3 shade=body*mix(float3(.80,.60,.57),float3(.90,.75,.70),smoothstep(.4,.75,body.b));
        float3 color=mix(shade,body,smoothstep(-.42,.38,lit)*mix(.35,1.,ao));
        color*=mix(float3(.76,.64,.63),float3(1),ao);
        color+=body*.085*smoothstep(.45,.95,lit);
        color+=body*float3(.10,.055,.03)*saturate(-n.y)*ao;
        // The edge turns into a deeper version of its own colour.
        color=mix(color,color*float3(.70,.53,.50),.75*(1.-smoothstep(.08,.52,n.z)));
        color+=gloss*.62*smoothstep(.925,.985,dot(n,normalize(float3(-.30,.62,.74))));
        float skin=onHead*(1-onTip);
        if(skin>.001) {
            float3 m=float3(q.xy,abs(q.z));
            float3 blush=(m-(dog?float3(6.0,-4.9,6.6):float3(4.4,-4.6,8.0)))*float3(.42,.62,.42);
            float3 view=float3(dot(ray,k.forward.xyz),dot(ray,k.up.xyz),dot(ray,k.side.xyz));
            float3 c=mix(color,float3(1.,.50,.40),.42*exp(-dot(blush,blush)));
            color=mix(color,expression(c,q,face.z,aa,paint,k.mood,view),skin);
        }
        return saturate(color);
    }

    fragment float4 draw(float4 pixel [[position]],constant float4 &info [[buffer(0)]],
                         constant Bone *b [[buffer(1)]],constant float4 &face [[buffer(2)]],
                         constant float4 &paint [[buffer(3)]],constant Skull &k [[buffer(4)]]) {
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
        float4 result=float4(0,0,0,ground);
        float range=20.0+42*abs(face.y);
        // A ray that grazes an ear or a cheek keeps that near miss, then goes
        // on. The two surfaces blend, so inner contours are smooth as well.
        float z=range,last=99,graze=99;
        float3 rim=0,pos=0;
        bool hit=false;
        // Seen from the front, a ray can skim the whole length of a dachshund.
        // A fixed bound compiles to twice the speed of one that varies.
        for(int i=0;i<184;i++) {
            pos=origin+ray*z;
            float d=field(pos,b,k);
            if(d<0.02){hit=true;break;}
            if(d>last && last<px && graze>px){graze=last;rim=pos+ray*max(last*0.96,0.07);}
            last=d;
            z-=max(d*0.96,0.07);
            if(z < -range)break;
        }
        float over=soft(graze-0.42*px,px*0.58);
        if(hit && over<.98)result=float4(shadeAt(pos,ray,face,paint,b,k,aa),1);
        if(over>.004)result=mix(result,float4(shadeAt(rim,ray,face,paint,b,k,aa),1),over);
        return result;
    }
    """#
}
