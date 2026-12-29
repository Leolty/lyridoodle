/// The finish: lacquer, cedar, suede and rubber for him, soft flock for her.
extension Painter {
  static let coat = #"""
    vertex float4 tileVertex(uint i [[vertex_id]]) {
      return float4(i==1 ? 3 : -1,i==2 ? 3 : -1,0,1);
    }
    float3 tone(float r,float g,float b) {return pow(float3(r,g,b),2.2);}
    struct Finish { float3 color; float gloss,flock; };
    Finish blend(Finish a,Finish b,float t) {
        a.color=mix(a.color,b.color,t);a.gloss=mix(a.gloss,b.gloss,t);a.flock=mix(a.flock,b.flock,t);
        return a;
    }
    // One large window above and to the left, reflected.
    float window(float3 r) {
        float3 c=normalize(float3(-.42,.78,.47)),t=normalize(cross(c,float3(0,0,1))),s=cross(t,c);
        return step(0.,dot(r,c))*soft(abs(dot(r,t))-.40,.12)*soft(abs(dot(r,s))-.23,.12);
    }

    // Depth inside the glass: the iris lies on a plane behind the surface.
    float3 glass(float3 v,float3 view,float3 lamp,float3 gaze,float3 paint,float aa,thread float &wet) {
        float3 n=normalize(v);
        float3 in=refract(-view,n,1/1.3);
        float t=(.42*eyeSize-dot(v,gaze))/min(-.15,dot(in,gaze));
        float3 h=v+in*max(t,0.)-gaze*.42*eyeSize;
        float r=length(h)/eyeSize,e=aa/eyeSize;
        float glow=saturate(.46-1.05*dot(h,lamp)/eyeSize/.7);
        float3 iris=mix(dog?tone(.20,.085,.055):tone(.20,.07,.03),dog?tone(.76,.36,.13):tone(.86,.42,.09),glow*glow*(3-2*glow));
        iris=mix(iris,iris*paint*2.2,.25*glow);
        float3 c=mix(tone(.96,.90,.84),tone(.11,.04,.035),soft(r-.97,e));
        c=mix(c,iris,soft(r-.75,.05+e));
        c=mix(c,tone(.045,.018,.03),soft(r-(dog?.52:.50),.06+e));
        wet=1;
        return c;
    }

    float3 grain(float3 c,float3 q) {
        // Cedar. Barely there, and only when seen up close.
        float ring=length(q.yz*float2(1,1.3)-float2(9,2));
        return c*(1-.055*smoothstep(.55,1.,sin(ring*2.1+.25*sin(q.x*.33))));
    }

    Finish skin(float3 q,Field f,constant Skull &k,float3 paint,float edge) {
        float3 m=float3(q.xy,abs(q.z)),v=m-eyeSeat,up=eyeUp();
        float ahead=normalize(cross(up,eyeOut)).x;
        float2 d=float2(dot(v,cross(up,eyeOut))*sign(ahead),dot(v,up));
        Finish s;
        float3 dark=tone(.25,.095,.075);
        if(dog) {
            s.color=grain(tone(.98,.815,.62),q);
            s.gloss=.16;s.flock=.22;
            // The sharpener left one painted tongue over his left eye.
            float patch=length((q-float3(4.4,4.2,6.6))*float3(.95,.85,.9))-6.6;
            s.color=mix(s.color,tone(1.,.70,.17),soft(patch,edge));
            s.gloss=mix(s.gloss,.5,soft(patch,edge));
            // Expressive brown brows, sculpted as well as painted.
            float brow=q.z>0?k.lids.z:k.lids.w;
            float3 e=(m-float3(6.2,8.3+brow,4.7))/float3(3.6,1.05,1.75);
            s.color=mix(s.color,tone(.42,.19,.12),soft(length(e)-1,edge*.7));
            // The lead.
            float lead=15.4+.7*lobes(atan2(q.z,q.y)*.955)-q.x;
            Finish tip={paint,.95,0};
            s=blend(s,tip,soft(lead,edge));
        } else {
            float rise=max(q.x-5.,0.);
            float mask=q.y+2.1-.34*max(q.x-1.,0.)-.05*rise*rise+.16*m.z-.012*m.z*m.z-.32*max(m.z-9.5,0.);
            float3 fur=mix(tone(.94,.40,.12),tone(.80,.26,.09),smoothstep(2.,10.,q.y-.35*q.x));
            s.color=mix(fur,tone(1.,.945,.86),soft(mask,edge+.5));
            float brow=q.z>0?k.lids.z:k.lids.w;
            float3 e=(m-float3(6.4,6.2+brow,4.4))/float3(4.,1.05,1.5);
            s.color=mix(s.color,tone(1.,.80,.55),.85*soft(length(e)-1,edge));
            s.gloss=0;s.flock=1;
            // A single flick at the outer corner.
            float2 a=d-float2(-3.1,1.6),b=float2(-3.0,1.75);
            float t=saturate(dot(a,b)/dot(b,b));
            s.color=mix(s.color,dark,soft(length(a-b*t)-mix(.75,.12,t),edge)*step(3.,m.x+m.z)*smoothstep(.5,1.4,k.lids.x-k.lids.y));
        }
        // A soft dark rim where each lid meets the eye.
        float top=dot(v,up*cos(k.lids.x)-eyeOut*sin(k.lids.x));
        float low=-dot(v,up*cos(k.lids.y)-eyeOut*sin(k.lids.y));
        float shell=soft(f.lid-f.mouth+.02,.1)*soft(length(v)-eyeSize-.95,.2);
        s.color=mix(s.color,dark,shell*soft(max(top,low)-mix(top>low?.42:-.2,.60,smoothstep(1.2,.2,k.lids.x-k.lids.y)),edge*.7));
        // Warm cheeks.
        float3 c=(m-(dog?float3(5.2,-4.3,8.6):float3(3.6,-3.4,9.8)))*float3(.36,.50,.40);
        s.color=mix(s.color,tone(1.,.46,.38),.36*exp(-dot(c,c)));
        // The crease between lip and jaw.
        float taper=1-.75*q.z*q.z/(smile*smile);
        float line=max(abs(lip(q)),abs(q.z)-smile);
        if(k.mood.x>.02)line=min(line,mouthAt(q,k.mood.x)*2.2);
        line=soft(line-(dog?.36:.33)*taper,edge*.8)*smoothstep(dog?4.4:3.6,dog?5.2:4.4,q.x);
        s.color=mix(s.color,dark,line);
        return s;
    }

    Finish trunk(float3 p,Field f,constant Bone *b,float edge) {
        Finish s;
        float3 C=b[14].a.xyz,N=normalize(b[14].b.xyz-C+float3(5.,-4.,0));
        float along=dot(p-C,N);
        float3 low=p-b[13].b.xyz;
        float leg=soft(f.leg-f.trunk-.25,.12);
        if(dog) {
            float cut=along-1.4-2.3*lobes(atan2(p.z,p.y-C.y)*.955+.5);
            s.color=tone(1.,.70,.10);s.gloss=.85;s.flock=0;
            Finish wood={tone(.975,.80,.59),.12,.2};
            s=blend(s,wood,soft(-cut,edge)*(1-leg*soft(p.y-9.,1.)));
            Finish sock={tone(.40,.18,.12),.10,.55};
            return blend(s,sock,soft(f.paw-.8,edge));
        }
        // Airbrushed: a deep saddle melting into an apricot flank and pale belly.
        float mid=mix(b[12].a.y,b[13].b.y,saturate((p.x-b[12].a.x)/(b[13].b.x-b[12].a.x)));
        float h=p.y-mid;
        s.gloss=0;s.flock=1;
        s.color=mix(tone(.95,.42,.13),tone(.78,.25,.09),smoothstep(0.,6.5,h));
        s.color=mix(s.color,tone(1.,.90,.76),(1-smoothstep(-6.6,-3.4,h))*(1-leg));
        s.color=mix(s.color,tone(1.,.945,.86),smoothstep(-1.,.8,along-.6-.80*abs(p.z)+.15*max(-low.y,0.))*(1-leg));
        s.color=mix(s.color,tone(.23,.09,.09),max((1-smoothstep(4.6,8.6,p.y))*leg,1-smoothstep(.5,2.4,f.paw)));
        return s;
    }
    Finish tailCoat(float3 p,Field f,constant Bone *b,float3 paint,float edge) {
        Finish s={tone(1.,.70,.10),.85,0};
        if(dog)return s;
        float a=f.along,wave=cos(5*f.wrap+8.4*a);
        s.gloss=0;s.flock=1;
        s.color=mix(tone(.84,.30,.09),tone(.97,.47,.15),smoothstep(.1,.5,a));
        s.color=mix(s.color,tone(1.,.945,.85),soft(.50+.055*wave-a,.014+edge/45.));
        Finish wet={paint,1.,0};
        return blend(s,wet,soft(.735-.05*wave-a,edge/45.));
    }

    // Colour of the surface at p. Shapes that cross on the same pixel blend.
    float3 shadeAt(float3 p,float3 ray,constant float4 &face,constant float4 &paint,
                   constant Bone *b,constant Skull &k,float aa) {
        float2 e=float2(.1,-.1);
        float3 normal=0;
        for(int i=0;i<4;i++) {
            float3 o=i==0?e.xyy:i==1?e.yyx:i==2?e.yxy:e.xxx;
            normal+=o*field(p+o,b,k);
        }
        normal=normalize(normal);
        Field f=sampleAt(p,b,k,false);
        float3 q=faceSpace(p,b,k),ink=pow(paint.rgb,2.2);
        float3 right=float3(face.x,0,-face.y);
        float3 n=float3(dot(normal,right),normal.y,dot(normal,ray));
        float edge=aa*1.15;
        float3 lamp=normalize(float3(-.40,.76,.52));
        float3 toLamp=right*lamp.x+float3(0,lamp.y,0)+ray*lamp.z;

        float skull=f.head;
        Finish s=trunk(p,f,b,edge);
        s=blend(s,tailCoat(p,f,b,ink,edge),soft(f.tail-f.trunk,dog?edge:1.2));
        float rest=min(f.trunk,f.tail);
        if(dog) {
            float metal=soft(f.along+5.05,.12);
            Finish collar={mix(tone(1.,.47,.56),tone(.80,.77,.72),metal),mix(.35,1.4,metal),0};
            s=blend(s,collar,soft(f.tool-rest,edge));
            rest=min(rest,f.tool);
        }
        s=blend(s,skin(q,f,k,ink,edge),soft(skull-rest,edge));
        // Inside the mouth.
        float gum=smoothstep(.15,.45,-f.mouth)*soft(mouthAt(q,k.mood.x)-.12,.05)*step(.02,k.mood.x);
        Finish inside={tone(.44,.09,.11),.2,0};
        s=blend(s,inside,gum);
        rest=min(rest,skull);
        Finish tongue={tone(1.,.43,.45),.55,0};
        s=blend(s,tongue,soft(f.tongue-rest,edge));
        constant Ear &ear=k.ear[f.side];
        float3 v=q-ear.root.xyz;
        float down=dot(v,ear.axis.xyz)/ear.root.w;
        Finish leaf;
        if(dog) {
            leaf=Finish{mix(tone(.47,.215,.135),tone(.33,.135,.095),smoothstep(.1,.95,down)),0,1.};
        } else {
            float3 o=k.forward.xyz*ear.face.x+k.up.xyz*ear.face.y+k.side.xyz*ear.face.z;
            float across=dot(v,cross(ear.axis.xyz,ear.face.xyz));
            leaf=Finish{mix(tone(.90,.36,.11),tone(.23,.09,.09),smoothstep(.50,.72,down)),0,1.};
            float in=smoothstep(.10,.45,dot(normal,o))*soft(abs(across)-4.*(1-down)-.1,.5)*soft(down-.86,.06);
            leaf.color=mix(leaf.color,mix(tone(1.,.90,.78),tone(.98,.62,.50),smoothstep(.15,.6,down)),in);
        }
        s=blend(s,leaf,soft(f.ear-rest,edge));
        rest=min(rest,f.ear);
        if(!dog) {
            Finish button={tone(.14,.055,.065),1.,0};
            s=blend(s,button,soft(f.nose-rest,edge));
            rest=min(rest,f.nose);
        }
        float3 view=float3(dot(ray,k.forward.xyz),dot(ray,k.up.xyz),dot(ray,k.side.xyz));
        float onEye=soft(f.eye-rest,edge*.8);

        // A soft key with a real cast shadow, a cool sky and a warm bounce.
        float shade=1,z=.55;
        for(int i=0;i<9 && dot(n,lamp)>-.12;i++) {
            float d=mass(p+normal*.35+toLamp*z,b,k);
            shade=min(shade,.5+3.6*d/z);
            if(shade<0||z>22.)break;
            z+=clamp(d*1.1,.8,4.);
        }
        shade=smoothstep(0.,1.,saturate(shade));
        // The near sample sees every crease, the far ones only the big forms.
        float ao=saturate(.25+.75*field(p+normal*1.3,b,k)/1.3);
        ao*=saturate(.35+.65*mass(p+normal*3.6,b,k)/3.6)*saturate(.5+.5*mass(p+normal*8.,b,k)/8.);
        float lit=dot(n,lamp);
        float key=mix(saturate(lit),saturate(lit*.6+.4),.35+.25*s.flock)*mix(.12,1.,shade);
        float3 light=key*float3(1.13,1.03,.90);
        light+=ao*(.5+.5*n.y)*float3(.27,.30,.37);
        light+=ao*(.5-.5*n.y)*float3(.30,.21,.15)+.045;
        // Light that has passed through something warm.
        float3 color=s.color*light;
        color+=s.color*s.color*(1-key)*.16*ao;
        float rim=1-saturate(n.z);
        color+=s.flock*(.10+.5*s.color)*rim*rim*rim*.55*ao*(.6+.4*n.y);
        float3 r=float3(2*n.z*n.xy,2*n.z*n.z-1);
        float shine=window(r)*mix(.25,1.,shade);
        color+=s.gloss*(shine*.42+.16*rim*rim*rim*ao*(.6+.4*n.y));
        if(dog&&s.gloss>1.)color*=.72+.55*smoothstep(-.35,.5,r.y)-.4*soft(abs(r.y+.05)-.14,.1);

        if(onEye>.001) {
            float flip=q.z<0?-1.:1.;
            float3 m=float3(1,1,flip);
            float3 vl=q*m-eyeSeat;
            float3 lampIn=float3(dot(toLamp,k.forward.xyz),dot(toLamp,k.up.xyz),dot(toLamp,k.side.xyz))*m;
            float3 gaze=normalize(eyeOut*.55+k.gaze.xyz*m*.5+view*m*.55);
            float wet;
            float3 eye=glass(vl,view*m,lampIn,gaze,ink,aa,wet);
            // The upper lid casts a little shade on the ball.
            eye*=mix(float3(.45,.40,.42),float3(1.08),smoothstep(.15,.9,ao)*mix(.55,1.,shade));
            float2 glint=n.xy-float2(-.30,.42);
            eye=mix(eye,float3(1.1),soft(length(glint)-.235,edge/eyeSize));
            glint=n.xy-float2(.34,-.36);
            eye=mix(eye,mix(ink,float3(1),.45),.85*soft(length(glint)-.10,edge/eyeSize));
            eye+=.10*rim*rim;
            color=mix(color,eye,onEye);
        }
        // Roll off instead of clipping.
        color=color/(1+max(color-.82,0.)*.75);
        return pow(saturate(color),1/2.2);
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
