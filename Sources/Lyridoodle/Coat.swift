/// Short dense plush under a big soft light, with glass eyes and a wet brush.
extension Painter {
  static let coat = #"""
    vertex float4 tileVertex(uint i [[vertex_id]]) {
      return float4(i==1 ? 3 : -1,i==2 ? 3 : -1,0,1);
    }
    // Colors are tuned by eye for the sRGB character tile.
    constexpr float3 rgb(uint v) {
        return float3((v>>16)&255u,(v>>8)&255u,v&255u)/255.;
    }
    // Dyed pile grows deeper and warmer in shade. It never turns gray.
    struct Dye { float3 dark,mid,lit; };
    Dye blend(Dye a,Dye b,float t) {
        return Dye{mix(a.dark,b.dark,t),mix(a.mid,b.mid,t),mix(a.lit,b.lit,t)};
    }
    constant Dye brown={rgb(0x5E1808),rgb(0x9A3617),rgb(0xD25F37)};
    constant Dye yellow={rgb(0xD76606),rgb(0xF89409),rgb(0xFFB631)};
    constant Dye cream={rgb(0xDD9F70),rgb(0xF8CFA8),rgb(0xFFEBD3)};
    constant Dye orange={rgb(0xBE3F04),rgb(0xF27012),rgb(0xFF9734)};
    constant Dye pink={rgb(0xB9404E),rgb(0xF07478),rgb(0xFCA0A0)};
    constant float3 lash=rgb(0x2B130E);

    // MARK: Pile
    // Returns strand direction and height in coordinates tied to each part.
    float4 pile(float3 x,float3 n) {
        // Warp broad loops in the nap, then light the fine ridges that
        // follow them. Changing direction gradually keeps neighbouring
        // fibres together instead of scattering speckles across the fur.
        float3 q=x*.76;
        q+=1.25*sin(q.yzx*.93+float3(0,2,4))+.62*sin(q.zxy*1.61+float3(1,5,3));
        float3 a=float3(1.1,.32,-.65),b=float3(-.55,1.17,.35),c=float3(.38,.64,1.1);
        float3 t=float3(dot(q,a),dot(q,b),dot(q,c));
        float3 s=sin(t),cs=cos(t);
        float wave=2.78*(s.x+.79*s.y+.64*s.z)+.38*sin(1.9*t.z+1.3*t.y);
        float3 slope=(cs.x*a+.79*cs.y*b+.64*cs.z*c)*cos(wave);
        slope-=n*dot(n,slope);
        float strand=.62*sin(wave)+.38*sin(2.25*wave+1.45*t.y+t.z);
        // Each curl is short. It rises out of the nap and sinks back in.
        float curl=.22+.78*smoothstep(-.55,.75,sin(1.55*t.x-2.1*t.z+1.2*s.y)+.35*cs.x);
        float loft=.5+.40*strand*curl+.05*s.x+.04*cs.z;
        return float4(slope*.66*curl,saturate(loft));
    }

    // MARK: Markings
    Dye faceDye(float3 q,constant Skull &k,float aa,float ruffle) {
        float a=abs(q.z);
        Dye d;
        if(dog) {
            // The cream mask climbs the bridge of the muzzle between the eyes.
            float edge=q.y+23.5-22.*(1.-smoothstep(5.,37.,a))+.10*max(0.,30.-q.x);
            edge=join(edge,cone0(q)-.8,22.);
            edge=min(edge,77.-q.x);
            d=blend(brown,cream,soft(edge+ruffle,aa)*smoothstep(-20.,-8.,q.x));
        } else {
            // Behind the cheek it runs on to a point instead of turning up.
            float back=a+.7*max(0.,-4.-q.x);
            float edge=-2.-.0029*back*back-5.1*smoothstep(9.,30.,a)*(1.-smoothstep(38.,64.,a));
            // It fades up the bridge of her nose.
            d=blend(orange,cream,soft(q.y-edge+ruffle,aa+9.*(1.-smoothstep(4.,24.,a)))*smoothstep(-5.,5.,q.x+26.+.6*min(0.,q.y+22.)*smoothstep(34.,62.,a)));
        }
        return d;
    }
    // The outer corner of the lash line runs a little way onto the fur.
    float lashAt(float3 q,constant Skull &k,float aa) {
        float3 e=eyeSpace(q);
        float rim=eyeRound(e)-APERTURE-mix(-1.4,dog?1.55:1.8,smoothstep(-5.,14.,e.y));
        float2 a=float2(18.,-1.2),b=dog?float2(20.5,-2.):float2(25.5,-4.8);
        float2 v=e.xy-a,w=b-a;
        float t=saturate(dot(v,w)/dot(w,w));
        if(!dog)rim=min(rim,length(v-w*t)-mix(3.,.46,t));
        // Once her lids meet over the glass, only the line between them is dark.
        float gap=k.lids.x-k.lids.y;
        float open=dog?smoothstep(.2,1.3,gap):smoothstep(1.0,1.2,gap);
        // Asleep it is one drooping line. Laughing, it arches.
        float x=e.x/APERTURE*(dog?.86:.80),arc=(.42-.90*k.mood.y+.35*k.mood.z)*(1.-x*x);
        float line=length(float2(max(0.,abs(x)-.80)*APERTURE*1.2,e.y-APERTURE*(.5*(k.lids.x+k.lids.y)+arc)));
        float closed=soft(line-max(1.9,.45*aa),aa)*(dog?smoothstep(.45,.1,gap):smoothstep(1.2,1.0,gap));
        return max(soft(rim,aa)*open,closed)*step(dog?20.:8.,q.x);
    }
    Dye earDye(float3 c,constant Ear &e,float aa,float ruffle) {
        float L=e.root.w;
        if(dog) {
            // Two rounded lobes of brown over a yellow tip.
            float edge=L-6.+16.*scallop(c.y/47.+.38);
            return blend(brown,yellow,soft(edge-c.x+ruffle,aa));
        }
        float s=saturate(c.x/L);
        float cup=stroke(float3(c.xy,0),float4(16,0,0,20.5),float4(L-10.,0,0,3.5))-leaf(c.x/L);
        return blend(brown,cream,soft(cup+ruffle,aa+.6)*smoothstep(-2.,2.,c.z+.0042*c.y*c.y+mix(24.,9.,s)));
    }
    Dye bodyDye(float3 p,Field f,constant Bone *b,float aa,float ruffle) {
        float3 chest=b[13].b.xyz;
        float limb=soft(f.leg-f.trunk-.35,.5);
        float front=(p.x-chest.x)/UNIT,z=p.z/UNIT;
        Dye d=dog?yellow:orange;
        if(dog) {
            // A scalloped saddle from the tail to a collar round the neck.
            float t=f.span,u=1.-t;
            float edge=-1.+26.*u*u-13.*scallop(t*3.05-.55)+.0012*z*z;
            float back=max(edge-f.rise,-12.-t*175.+.010*(f.rise-36.)*(f.rise-36.));
            d=blend(d,brown,soft(back+ruffle,aa));
        } else {
            float belly=max(f.rise+31.-.004*z*z,front+26.);
            d=blend(d,cream,soft(max(belly,limb*20.-6.)+ruffle,aa));
        }
        // The bib is one soft drop from the throat to the belly.
        float2 drop=dog?float2(z,f.rise+14.)/float2(48.,66.):float2(z,min(0.,f.rise-10.))/float2(42.,62.);
        // It keeps to the throat side of the neck, also when she lies down.
        float2 neck=normalize(b[14].b.xy-b[14].a.xy),way=p.xy-b[14].a.xy;
        if(!dog)front=min(front,(way.x*neck.y-way.y*neck.x)/UNIT+26.);
        float bib=max((dog?20.:16.)-front,(length(drop)-1.)*(dog?48.:42.));
        d=blend(d,cream,soft(bib+ruffle,aa)*(1.-limb));
        // Socks end in one level line above the toes.
        float sock=max(f.pad.y-(dog?1.82:1.78),length(f.pad-float3(.8,0,0))-4.7)/UNIT+.5*ruffle;
        return blend(d,brown,soft(sock,aa+1.4)*soft(f.leg-f.trunk-.9,.3));
    }
    // Distance from the tip along a curved tail, in sheet units.
    float fromTip(float3 p,constant Bone *b) {
        float sum=1e-9,at=0,run=0;
        for(int i=22;i>15;i--) {
            float3 v=b[i].a.xyz-b[i].b.xyz,w=p-b[i].b.xyz;
            float l=length(v),t=dot(w,v)/(l*l),c=clamp(t,i==22?-1.:0.,1.);
            float d=length(w-v*c)-mix(b[i].b.w,b[i].a.w,saturate(t));
            float near=exp(-3.*(d+2.));
            sum+=near;at+=near*(run+c*l);
            run+=l;
        }
        // Keep the markings proportional when the plume folds under her chin.
        return at / (sum * UNIT) * clamp(33.5 / run, .94, 1.52);
    }
    Dye tailDye(float3 p,constant Bone *b,float3 pigment,float aa,float ruffle,thread float &wet) {
        wet=0;
        float l=fromTip(p,b);
        // Bristles break the edge of the paint into little points.
        Dye paint={pigment*pigment*float3(.62,.66,.80),pigment,mix(pigment,float3(1),.13)};
        Dye d=blend(orange,cream,soft(l-140.+ruffle,aa+7.));
        wet=soft(l-78.+ruffle,aa+4.);
        return blend(d,paint,wet);
    }

    // MARK: Eyes
    float3 eyeColor(float3 q,constant Skull &k,float3 n,float aa,thread float &fur) {
        float3 e=eyeSpace(q);
        float side=q.z<0?-1.:1.;
        // Leave some white on the outside, wherever they look.
        float3 look=normalize(float3(k.gaze.xy,k.gaze.z*side));
        float3 g=normalize(mix(SOCKET,look,.21)),out=normalize(float3(-g.z,0,g.x));
        float3 v=float3(q.xy,abs(q.z))-EYE;
        float2 u=float2(dot(v,out),dot(v,cross(out,g)));
        float r=length(u);
        // The curved lid throws one broad shadow across the entire eye.
        float radius=dog?16.2:15.95;
        float rim=eyeRound(e)-APERTURE;
        float top=smoothstep(-9.,13.,e.y);
        float border=smoothstep(-7.,1.2,rim);
        float3 color=mix(rgb(0xFFEED8),rgb(0x975E4D),.34*border+.20*top);
        // Amber fibres fall into shade under the top lid.
        float glow=smoothstep(-10.,13.,-u.y-.13*abs(u.x));
        float3 iris=mix(rgb(0x38160A),rgb(0xCE6E20),glow);
        float fibers=sin(atan2(u.y,u.x)*32.+.35*r);
        iris*=1.+.044*fibers*soft(aa-1.4,1.);
        iris=mix(iris,rgb(0x30120B),smoothstep(radius-3.4,radius,r));
        iris=mix(iris,rgb(0x130D0C),soft(r-9.55,aa+.8));
        float irisMask=soft(r-radius,aa+.2);
        color=mix(color,iris,irisMask);
        color*=1.-.30*border*top;
        // A soft window reflection shares the curvature of the cornea.
        float2 h=u-float2(1.2,6.7);
        float oval=length(h*float2(1.,1.12));
        float sky=smoothstep(.3,6.,u.y)*(1.-smoothstep(7.,17.,u.y));
        color=mix(color,rgb(0x97B4D3),.21*sky*irisMask);
        float spark=soft(oval-4.1,aa+.44);
        float3 highlight=mix(rgb(0x6688A3),rgb(0xEBDDD1),smoothstep(-3.7,3.6,h.y));
        color=mix(color,highlight,.85*spark);
        color+=.085*exp(-.018*oval*oval);
        float edge=soft(-rim-mix(-1.2,1.45,top),aa+.42);
        color=mix(color,lash,edge*mix(.21,.91,top));
        // Furry lids slide over the ball and leave a dark lash line.
        float x=e.x/APERTURE*(dog?.86:.80),arc=(.42-.90*k.mood.y+.35*k.mood.z)*(1.-x*x);
        float closing=saturate(1.-(k.lids.x-k.lids.y)/2.5);
        float high=e.y-APERTURE*(k.lids.x+arc*closing),low=APERTURE*(k.lids.y+arc*closing)-e.y;
        float lid=max(high,low),seam=soft(abs(lid)-mix(.9,1.7,closing),aa+.2);
        fur=soft(-lid,aa);
        float shut=smoothstep(.02,.10,closing);
        color=mix(color,lash,seam*shut);
        fur*=(1.-seam)*shut;
        return color;
    }

    float3 tin(float3 n,float l) {
        // Brushed tin, seen under the same window and floor.
        float band=.5+.5*n.x;
        float v=.50+.42*smoothstep(.05,.42,band)*(1.-smoothstep(.42,.74,band))
            +.20*smoothstep(.78,.96,band);
        float3 c=mix(rgb(0x7E6A64),rgb(0xF4ECE8),v);
        c*=.80+.22*smoothstep(-.4,.7,n.y);
        return c;
    }

    float3 shadeAt(float3 p,float3 ray,constant float4 &face,constant float4 &paint,
                   constant Bone *b,constant Skull &k,float px) {
        float h=clamp(px*.28,.03,.13);
        Field f=sampleAt(p,b,k);
        float here=shape(f),near=1.;
        float3 normal=0;
        // Portraits add one more look, at the room just above the surface.
        for(int i=0;i<(plush?4:3);i++) {
            float3 s=i==3?normal*.9:float3(i==0,i==1,i==2)*h;
            float d=field(p+s,b,k);
            if(i<3)normal[i]=d-here;
            if(i==2)normal=normalize(normal);
            if(i==3)near=saturate(.5+.5*d/.9);
        }
        float3 q=faceSpace(p,b,k);
        float3 right=normalize(cross(float3(0,1,0),ray));
        float aa=px*.72,au=aa/UNIT;

        // Which part owns this point. Pile is combed in that part's space.
        float bodyD=min(f.trunk,f.tail);
        float onTool=dog?soft(f.tool-min(bodyD,min(f.head,f.ear)),aa*.6):0.;
        float onNose=soft(f.nose-min(f.head,f.ear),aa*.6);
        float onEye=soft(f.eye-min(min(f.head,f.ear),bodyD),aa*.6);
        float onEar=soft(f.ear-min(f.head,bodyD),aa*.6);
        float onHead=soft(f.head-bodyD,aa*.6);
        float onTail=soft(f.tail-f.trunk,aa*.6);
        float3 c=earSpace(q,k.ear[f.side]);

        // Strands only appear once a pixel is small enough to hold one.
        float detail=plush?1.-smoothstep(.10,.30,px):0.;
        float smoothSkin=dog?soft(cone0(q)-3.,3.)*(1.-onEar)*onHead:0.;
        float ruffle=0,height=.5,gloss=0;
        float3 fuzzy=normal;
        if(plush && onNose<.9 && onTool<.9) {
            float3 x,nn;
            if(onEar>.5){
                x=c+float3(0,0,200*f.side+90);
                constant Ear &e=k.ear[f.side];
                float3 m=float3(dot(normal,k.forward.xyz),dot(normal,k.up.xyz),dot(normal,k.side.xyz));
                nn=float3(dot(m,e.axis.xyz),dot(m,cross(e.axis.xyz,e.face.xyz)),dot(m,e.face.xyz));
                float4 s=pile(x,nn);
                height=s.w;
                float3 w=e.axis.xyz*s.x+cross(e.axis.xyz,e.face.xyz)*s.y+e.face.xyz*s.z;
                fuzzy=k.forward.xyz*w.x+k.up.xyz*w.y+k.side.xyz*w.z;
            } else if(onHead>.5) {
                nn=float3(dot(normal,k.forward.xyz),dot(normal,k.up.xyz),dot(normal,k.side.xyz));
                float4 s=pile(q,nn);
                height=s.w;
                fuzzy=k.forward.xyz*s.x+k.up.xyz*s.y+k.side.xyz*s.z;
            } else {
                x=onTail>.5?p-b[19].b.xyz:p-float3(b[12].b.x,b[12].b.y,0);
                if(f.leg<f.trunk+.4)x=f.pad+float3(30,0,0);
                float4 s=pile(x/UNIT+300.,normal);
                height=s.w;
                fuzzy=s.xyz;
            }
            if(!dog && onTail>.5)gloss=soft(fromTip(p,b)-77.,4.);
            ruffle=(height-.5)*2.*detail;
            float amount=detail*(1.-.77*smoothSkin)*(1.-.75*gloss);
            fuzzy=normalize(normal+fuzzy*.27*amount);
            height=mix(.5,height,amount);
        }

        // Dyes meet in a soft feathered edge.
        float feather=au+1.8*detail;
        float wet=0;
        Dye d=dog?yellow:orange;
        if(onHead*(1.-onEar)<1. && onEar<1.)d=bodyDye(p,f,b,feather,ruffle);
        if(!dog)d=blend(d,tailDye(p,b,paint.rgb,feather,ruffle,wet),onTail);
        d=blend(d,faceDye(q,k,feather,ruffle),onHead);
        d=blend(d,earDye(c,k.ear[f.side],feather,ruffle),onEar);
        wet*=onTail*(1.-onHead)*(1.-onEar);
        if(dog)d=blend(d,pink,onTool);
        float3 pigment=paint.rgb;
        Dye nose=dog?Dye{pigment*pigment*float3(.55,.6,.75),pigment*.93,mix(pigment,float3(1),.18)}
            :Dye{rgb(0xA9343F),rgb(0xEC6168),rgb(0xF98C8C)};
        d=blend(d,nose,onNose);

        // A wide window above and to the left, a pale room and a warm floor.
        float3 n=float3(dot(fuzzy,right),fuzzy.y,dot(fuzzy,ray));
        float3 flat=float3(dot(normal,right),normal.y,dot(normal,ray));
        float ndl=dot(n,normalize(float3(-.36,.84,.42)));
        // Fur parts and darkens where two soft shapes press together.
        float seam=min(max(f.ear,f.head),max(min(f.head,f.ear),bodyD)+.25);
        float3 L=normalize(right*(-.42)+float3(0,.80,0)+ray*.45);
        float cast=1.,wide=1.;
        for(int i=0;i<4;i++) {
            float span=float(i*i)*1.3+.9;
            float d=mass(p+(i==0?normal*3.4:normal*.35+span*L),b,k);
            if(i==0)wide=saturate(d/3.4);
            else cast=min(cast,2.*d/span);
        }
        float occlusion=mix(.46,1.,wide)*mix(.76,1.,smoothstep(.45,1.,near));
        occlusion*=mix(dog?.60:.72,1.,smoothstep(-.12,1.18,seam));
        if(!dog)occlusion=mix(occlusion,1.,.45*onEar);
        cast=smoothstep(-.58,.85,cast);
        float key=saturate((ndl+.38)/1.38);
        float sky=.5+.5*n.y;
        float tone=(.53*key*mix(.45,1.,cast)+.29*sky+.17*saturate(n.z))*occlusion;
        tone+=.078*saturate(-n.y)*wide;
        float3 color=mix(d.dark,d.mid,smoothstep(.04,.64,tone));
        color=mix(color,d.lit,smoothstep(.60,1.03,tone));
        color*=.78+.22*smoothstep(.03,.4,tone);
        // Light catches the ends of the pile at every edge.
        float edge=pow(1.-saturate(flat.z),3.);
        float downy=(1.-onNose)*(1.-onTool)*(1.-onEye)*(1.-.7*wet);
        float napLight=(.26+.74*sky)*occlusion;
        float sheen=pow(1.-saturate(flat.z),1.65)*.23;
        color+=downy*(sheen+.044*key*key)*napLight*(d.lit*.74+.16);
        color+=downy*detail*(height-.46+.55*max(0.,height-.60))*(.150+.095*cast)*(.48+.52*sky)*(.52+.48*color);
        // A little of the warm floor bounces up under the muzzle.
        color+=downy*saturate(-flat.y)*(.048*wide)*float3(1.,.64,.38);
        // Cast a narrow, warm shadow from the upper lid onto the coat.
        if(onHead>0. && onEar<1. && q.x>0.) {
            float3 e=eyeSpace(q);
            float ring=eyeRound(e)-APERTURE;
            float fold=exp(-.068*ring*ring)*smoothstep(-10.,12.,e.y);
            color*=1.-float3(.13,.19,.23)*fold*onHead*(1.-onEar);
        }

        if(dog && onTool>0.) {
            float ring=soft(f.along+2.9,aa)*onTool;
            color=mix(color,tin(flat,f.along)*mix(.55,1.,occlusion),ring);
        }
        // Satin on the rubber, gloss on the nose and the wet end of the brush.
        float3 H=normalize(normalize(float3(-.26,.8,.55))+float3(0,0,1));
        float spec=saturate(dot(flat,H));
        color+=onNose*(.11*smoothstep(.66,1.,spec)+.134*smoothstep(.954,1.,spec)+.08*edge);
        color+=wet*(.10*smoothstep(.84,.99,spec)+.08*edge);
        color+=onTool*.085*smoothstep(.82,1.,spec);

        // Toes, the crease under the nose and the inside of a grin.
        if(f.leg<f.trunk+.3 && f.pad.x>.6) {
            float groove=abs(abs(f.pad.z)-(.68+.067*f.pad.x))-.095;
            float toe=soft(groove,max(aa,.12))*smoothstep(.92,2.5,f.pad.x)*soft(f.pad.y-.97,.65);
            color=mix(color,brown.dark*.62,toe*min(1.,.31/aa)*.58*(1.-onHead)*(1.-onTail)*(1.-onEar));
        }
        float skin=onHead*(1.-onEar)*(1.-onNose)*(1.-onEye);
        if(skin>0.) {
            color=mix(color,lash*1.15,lashAt(q,k,au)*skin);
            float open=k.mood.x;
            if(q.x>(dog?62.:36.)) {
                float hollow=soft(f.mouth/UNIT-.45,au*.86+.61)*smoothstep(.03,.12,open)*skin;
                float top=lipLine(q.z,open),h=max(.01,(dog?21.5:17.)*open);
                float2 t=float2(q.z,q.y-lipLine(0.,open)+h*.948);
                float tongue=soft((length(t/float2(dog?16.:9.,h*.594))-1.)*9.,au);
                float3 inside=mix(rgb(0x350906),rgb(0x781910),smoothstep(0.,19.,top-q.y));
                float3 lick=mix(rgb(0x9C2126),rgb(0xF57368),smoothstep(.16,.91,1.-t.y/h));
                lick*=.72+.28*soft(length(t/float2(17.,h*.57))-.63,.39);
                lick*=1.-.12*soft(abs(q.z)-.32,1.6)*smoothstep(.1,.4,t.y/h);
                float3 mouth=mix(inside,lick,tongue);
                mouth*=.70+.30*smoothstep(-.8,3.,-f.mouth/UNIT);
                color=mix(color,mouth,hollow);
                float w=max(.7,.38*au);
                float a=abs(q.z),line;
                if(dog) {
                    line=length(float2(max(0.,a-20.),q.y-lipLine(min(a,20.),0.)));
                    // An open smile tucks into a little crease in each cheek.
                    float2 c=float2(a-20.6,q.y-lipLine(20.6,open)),v=float2(5.4,4.4);
                    float crease=length(c-v*saturate(dot(c,v)/dot(v,v)));
                    line=mix(line,crease,smoothstep(.02,.10,open));
                    line=min(line,length(float2(q.z,q.y-clamp(q.y,-36.,-19.)))+.9);
                } else {
                    line=length(float2(max(0.,a-23.),q.y-lipLine(min(a,23.),0.)));
                    line=min(line,length(float2(q.z,q.y-clamp(q.y,-28.5,-15.)))+.25);
                }
                float ink=soft(line-w,max(au*.9,.7))*min(1.,2.1/au);
                color=mix(color,rgb(0x763122),ink*(dog?.56:.68)*skin*(1.-hollow));
            }
        }
        if(onEye>0.) {
            float lid;
            float3 glass=eyeColor(q,k,flat,au,lid);
            float shade=mix(.81,1.,occlusion);
            Dye coat=dog?brown:orange;
            float3 cover=mix(mix(coat.dark,coat.mid,smoothstep(.1,.6,tone)),coat.lit,smoothstep(.55,1.,tone));
            color=mix(color,mix(glass*shade,cover,lid),onEye);
        }
        return saturate(color);
    }

    fragment float4 draw(float4 pixel [[position]],constant float4 &info [[buffer(0)]],
                         constant Bone *b [[buffer(1)]],constant float4 &face [[buffer(2)]],
                         constant float4 &paint [[buffer(3)]],constant Skull &k [[buffer(4)]]) {
        float px=1.0/info.y;
        float2 xy=float2(pixel.x*px-info.z,info.w-pixel.y*px);
        // A long lens a little above the back. Perspective is measured from
        // the depth of the tool, so the tool never drifts off its word.
        float far=face.z,eye=face.w;
        float3 view=float3(face.y,0,face.x),right=float3(face.x,0,-face.y);
        float3 plane=right*xy.x+float3(0,xy.y,0)+view*info.x;
        float3 ray=normalize(view*(info.x+far)+float3(0,eye,0)-plane);
        float3 origin=plane-ray*info.x;
        // Contact under each paw, and a wide faint pool under the body.
        float ground=0;
        if(xy.y<7) {
            float clear=1;
            float ledge=-eye*info.x/far;
            for(int j=2;j<12;j+=3) {
                float3 a=b[j].a.xyz;
                float deep=a.x*face.y+a.z*face.x;
                float zoom=far/(far+info.x-deep);
                float2 s=xy-float2(((a.x+.86)*face.x-a.z*face.y)*zoom,eye-(eye-ledge-.10)*zoom);
                float lift=max(0.,a.y-ledge-b[j].a.w);
                float contact=exp(-.085*s.x*s.x-2.2*s.y*s.y);
                clear*=1.-(.36+.48*contact)*contact/(1.+.76*lift);
            }
            float3 mid=b[12].b.xyz;
            float2 s=xy-float2(mid.x*face.x-mid.z*face.y,-.3);
            float reach=mix(9.,.5*(b[13].b.x-b[12].a.x)+9.,abs(face.x));
            clear*=1-.205*exp(-1.5*s.x*s.x/(reach*reach)-.19*s.y*s.y);
            ground=(1-clear)*smoothstep(-8.8,-5.,xy.y);
        }
        ground*=1.-k.level.w; // In the air there is nothing to touch.
        float4 result=float4(rgb(0x2A1412)*ground,ground);
        float range=24.0+24*abs(face.y);
        // A ray that grazes an ear or a cheek keeps that near miss, then goes
        // on. The two surfaces blend, so inner contours are smooth as well.
        float z=range,last=99,graze=99,shelf=-99;
        float3 rim=0,pos=0;
        bool hit=false;
        // Up close, loose fibers stand off the edge.
        float detail=plush?1.-smoothstep(.10,.30,px):0.,nap=max(1.4*px,.24*detail);
        for(int i=0;i<150;i++) {
            pos=origin+ray*z;
            float d=field(pos,b,k);
            if(d<.02){hit=true;break;}
            if(d>last && last<min(nap,graze) && (graze>9||z>shelf-7.)) {
                graze=last;rim=pos+ray*max(last*.9,.07);
                if(shelf<-90)shelf=z;
            }
            last=d;
            z-=max(d*.9,.07);
            if(z<-range)break;
        }
        // Stretched shapes report stretched distances. Measure the true one.
        if(graze<9) {
            float2 e=float2(.5*px,-.5*px);
            float3 s=0;
            for(int i=0;i<4;i++) {
                float3 o=i==0?e.xyy:i==1?e.yyx:i==2?e.yxy:e.xxx;
                s+=o*field(rim+o,b,k);
            }
            graze*=clamp(px*px/max(length(s),1e-4),.6,2.2);
        }
        float loose=0;
        if(plush && graze<9) {
            Field f=sampleAt(rim,b,k);
            float fur=min(min(f.trunk,f.tail),min(f.head,f.ear));
            float3 q=faceSpace(rim,b,k);
            loose=.068*detail*pow(pile(q*1.7,float3(0)).w,1.4)*step(fur+.02,min(f.nose,f.tool))*step(.7,f.eye);
            if(!dog && f.tail<fur+.02)loose*=smoothstep(80.,96.,fromTip(rim,b));
            if(dog)loose*=smoothstep(2.,12.,cone0(q));
        }
        float over=soft(graze-.42*px-loose,px*.72+.035*detail*step(.001,loose));
        for(int i=0;i<2;i++) {
            if(i==0?!hit||over>=.98:over<=.004)continue;
            float4 c=float4(shadeAt(i==0?pos:rim,ray,face,paint,b,k,px),1);
            result=i==0?c:mix(result,c,over);
        }
        return result;
    }
    """#
}
