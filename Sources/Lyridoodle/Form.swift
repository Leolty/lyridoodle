/// The sculpture: distance fields for two small maquettes. Lengths are points.
extension Painter {
  static let form = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a,b; };
    struct Ear { float4 root,axis,face,bend; };
    // Everything about the head arrives in skull space, ready to use.
    struct Skull {
        float4 forward,up,side;
        float4 mood;   // jaw, nap, tongue, wet
        float4 lids;   // upper edge, lower edge, brow on each side
        float4 gaze;
        Ear ear[2];
    };
    // One pipeline per animal, so neither pays for the other.
    constant bool dog [[function_constant(0)]];

    float join(float a,float b,float w) {
        float f=saturate(.5+.5*(b-a)/w);
        return mix(b,a,f)-w*f*(1-f);
    }
    float carve(float a,float b,float w) {return -join(-a,b,w);}
    float stroke(float3 p,float4 a,float4 b) {
        float3 v=b.xyz-a.xyz,q=p-a.xyz;
        float d=b.w-a.w,k=dot(v,v);
        float t=dot(q,v)/max(k,.001);
        float side=length(q-v*t);
        t=saturate(t+d*side*rsqrt(max(.001,k*(k-d*d))));
        return length(q-t*v)-mix(a.w,b.w,t);
    }
    float rod(float3 p,Bone b) {return stroke(p,b.a,b.b);}
    float ball(float3 p,float4 b) {return length(p-b.xyz)-b.w;}
    float egg(float3 p,float3 r) {
        float k=length(p/r);
        return k*(k-1)/max(length(p/(r*r)),1e-3);
    }
    float soft(float x,float w) {return 1-smoothstep(-w,w,x);}
    float lobes(float x) {return sqrt(abs(cos(3.14159*x))+.02);}

    float3 faceSpace(float3 p,constant Bone *b,constant Skull &k) {
        p-=b[15].a.xyz;
        return float3(dot(p,k.forward.xyz),dot(p,k.up.xyz),dot(p,k.side.xyz));
    }
    // Glass eyes, set into the skull and mirrored across the nose.
    constant float3 eyeSeat=dog?float3(6.1,2.5,5.7):float3(5.6,1.15,5.35);
    constant float eyeSize=dog?4.15:3.95;
    constant float3 eyeOut=dog?float3(.755,.10,.648):float3(.755,.04,.655);
    float3 eyeUp() {
        // The lids fall away towards the temples, which keeps them kind.
        float3 v=dog?float3(-.16,1,.14):float3(-.10,1,.09);
        return normalize(v-eyeOut*dot(v,eyeOut));
    }

    // Lips follow one curved sheet through the muzzle, so the corners always
    // rise. An open mouth hangs below it and tapers into those corners.
    constant float smile=dog?5.1:4.5;
    float lip(float3 q) {
        float back=max(0.,(dog?13.:9.8)-q.x);
        return q.y-(dog?-4.7:-3.35)-(dog?.070:.105)*q.z*q.z-(dog?.022:.034)*back*back;
    }
    float mouthAt(float3 q,float open) {
        float y=lip(q),drop=open*(dog?4.6:3.4)*(1-q.z*q.z/(smile*smile));
        // Steep slopes, so step half as far.
        return max(max(y*.75,(-y-drop)*.45),(dog?4.6:3.8)-q.x);
    }

    struct Field {
        float trunk,leg,paw,tail,tool,head,tongue,eye,lid,ear,nose,mouth;
        float along,wrap;   // where a point sits on the tail
        int side;
    };

    void sculptHead(float3 q,constant Skull &k,thread Field &f) {
        float3 m=float3(q.xy,abs(q.z));
        float brow=q.z>0?k.lids.z:k.lids.w;
        float d;
        if(dog) {
            d=egg(m-float3(-1.4,1.3,0),float3(10.8,10.1,10.7));
            d=join(d,ball(m,float4(2.2,-4.0,4.9,5.2)),3.2);
            d=join(d,stroke(q,float4(4.0,-1.2,0,5.7),float4(20.4,0,0,2.6)),3.0);
            d=join(d,egg(m-float3(9.8,-2.9,2.5),float3(4.6,2.8,2.9)),2.0);
            d=join(d,egg(m-float3(5.9,8.0+brow,4.7),float3(1.7,1.2,2.0)),1.3);
        } else {
            d=egg(m-float3(-.9,.9,0),float3(9.9,9.1,10.7));
            d=join(d,egg(m-float3(1.6,-3.1,5.5),float3(5.6,4.5,5.2)),2.4);
            d=join(d,stroke(m,float4(-1.2,-2.4,8.4,3.7),float4(-6.6,-3.6,14.7,.5)),1.6);
                        d=join(d,stroke(q,float4(4.8,-2.5,0,4.9),float4(11.4,-.8,0,2.2)),2.8);
            d=join(d,egg(m-float3(8.7,-2.4,1.6),float3(3.0,1.9,2.0)),1.2);
            d=join(d,egg(m-float3(6.0,5.9+brow,4.7),float3(1.7,1.0,2.3)),1.5);
        }
        // Lids are real shells that close over the glass.
        float3 v=m-eyeSeat,up=eyeUp();
        float shell=length(v)-eyeSize-mix(.42,-.35,smoothstep(1.7,2.65,k.lids.x-k.lids.y));
        float top=-dot(v,up*cos(k.lids.x)-eyeOut*sin(k.lids.x));
        float low=dot(v,up*cos(k.lids.y)-eyeOut*sin(k.lids.y));
        f.lid=max(shell,min(top,low));
        f.eye=length(v)-eyeSize;
        // The chin gives way as the mouth opens.
        float fall=k.mood.x*(dog?1.9:1.3);
        d=dog?join(d,stroke(q,float4(4.4,-4.7,0,4.0),float4(11.6+.3*fall,-5.4-fall,0,2.5)),1.3)
             :join(d,egg(q-float3(6.2,-4.3-.6*fall,0),float3(4.3,2.7+.5*fall,3.9)),1.2);
        f.mouth=d;
        d+=.32*exp(-6.*lip(q)*lip(q))*saturate(1.6-1.6*q.z*q.z/(smile*smile))*step(dog?5.:4.2,q.x);
        if(k.mood.x>.02)d=carve(d,max(mouthAt(q,k.mood.x),-3.4-d),.25);
        f.head=join(d,f.lid,.9);
        if(dog) {
            float3 t=q-float3(10.6+3.*k.mood.z,-4.1-3.5*k.mood.x,0);
            float over=max(0.,q.x-14.2);
            t.y+=.17*over*over+.16*(q.x-10.)*k.mood.x;
            f.tongue=k.mood.z>.01?egg(t,float3(5.2,1.0,2.4))*.8:50;
        } else f.tongue=k.mood.x>.05?egg(q-float3(8.2,-3.0-3.2*k.mood.x,0),float3(2.6,.9,2.0)):50;
        f.nose=dog?50:egg(q-float3(12.3,.35,0),float3(2.0,1.75,2.35));
    }

    float earAt(float3 q,constant Ear &e) {
        float L=e.root.w;
        float3 v=q-e.root.xyz;
        float l=dot(v,e.axis.xyz),s=saturate(l/L);
        v-=e.bend.xyz*s*s;
        float across=dot(v,cross(e.axis.xyz,e.face.xyz)),deep=dot(v,e.face.xyz);
        float near=stroke(q,float4(e.root.xyz,7.),float4(e.root.xyz+e.axis.xyz*L+e.bend.xyz,2.4));
        if(!dog && near>1.6)return near;
        if(dog) {
            // A heavy suede leaf, narrow at the root, cupped around the cheek.
            float wide=.70+.42*s;
            return egg(float3(l-.49*L,across/wide,deep+.040*across*across),float3(L*.545,6.4,1.7))*.80;
        }
        // A cupped petal. The inside is really hollow.
        float bow=deep+.045*across*across;
        float3 c=float3(l,across,bow);
        float outer=stroke(c*float3(1,1,1.75),float4(0,0,0,6.3),float4(L-1.3,0,0,1.3))*.62;
        float cup=stroke(c*float3(1,1,1.3),float4(1.,0,3.5,4.9),float4(L-3.0,0,1.9,.8))*.76;
        return carve(outer,cup,.6);
    }

    // Rounded hexagon, one flat upwards: the barrel of a pencil.
    float hex(float2 v) {
        float3 a=abs(float3(v.x,.5*v.x+.866*v.y,.5*v.x-.866*v.y));
        float top=max(a.x,max(a.y,a.z))+1e-4;
        a/=top;a*=a;a*=a;a=a*a*a;
        return top*pow(a.x+a.y+a.z,1./12.);
    }

    Field sampleAt(float3 p,constant Bone *b,constant Skull &k,bool coarse) {
        Field f;
        // One continuous back through hips, middle and chest.
        float3 A=b[12].a.xyz,C=b[13].b.xyz,M=2*b[12].b.xyz-.5*(A+C);
        float t=saturate((p.x-A.x)/(C.x-A.x)),u=1-t;
        float3 v=p-(A*u*u+M*2*u*t+C*t*t);
        float r=b[12].a.w*u*(1-2*t)+b[12].b.w*4*t*u+b[13].b.w*t*(2*t-1);
        float around=dog?mix(length(v.yz),hex(v.yz),smoothstep(0.,.25,t)*smoothstep(1.04,.8,t)):length(v.yz*float2(1,1.07));
        float d=(length(float2(around,v.x))-r)*.96;
        d=join(d,rod(p,b[14]),dog?4.2:3.4);
        // The ruff ends in a point.
        if(!dog)d=join(d,stroke(p,float4(C+float3(2.6,.6,0),5.2),float4(C+float3(4.6,-4.8,0),2.8)),2.4);
        f.leg=50;f.paw=50;
        if(p.y<24) {
            for(int i=0;i<12;i+=3) {
                // A ray along the body must not step over a leg or the tail.
                float away=abs(p.x-b[i].a.x)-19.;
                if(away>8.){f.leg=min(f.leg,away);continue;}
                float3 w=p-b[i+2].a.xyz,toe=b[i+2].b.xyz-b[i+2].a.xyz;
                float2 dir=normalize(toe.xy);
                w=float3(dot(w.xy,dir),dot(w.xy,float2(-dir.y,dir.x)),w.z);
                // Weight sits in the toes: broad in front, flat underneath.
                float z=w.z/(1+.05*clamp(w.x,-2.,3.));
                float foot=egg(float3(w.x-(dog?1.5:1.2),w.y+.35,z),dog?float3(4.3,3.0,3.45):float3(3.6,2.65,2.75));
                foot+=.42*exp(-7.*(abs(z)-.95)*(abs(z)-.95))*smoothstep(1.4,3.,w.x);
                foot=max(foot,-w.y-b[i+2].a.w);
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.6);
                f.leg=min(f.leg,join(leg,foot,1.1));
                f.paw=min(f.paw,foot);
            }
        }
        f.trunk=join(d,f.leg,dog?2.0:2.4);

        f.tail=p.x-b[16].a.x-7.;
        f.tool=50;f.along=0;f.wrap=0;
        // Asleep, her tail comes round the front.
        if(f.tail<11. || (!dog && k.mood.y>0)) {
            f.tail=40;
            for(int i=16;i<(dog?22:23);i++)f.tail=join(f.tail,rod(p,b[i]),dog?.8:1.6);
            if(!dog)f.tail=f.tail*.86+(coarse?.8:0.);
            if(!dog && !coarse && f.tail<4.4) {
            float near[7],at[7],best=1e5;
            float3 out[7];
            for(int i=16;i<23;i++) {
                float3 s=b[i].a.xyz,w=b[i].b.xyz-s,q=p-s;
                float h=clamp(dot(q,w)/dot(w,w),i==16?-9.:0.,i==22?9.:1.);
                float3 e=q-w*h;
                float a=dot(e,e);
                near[i-16]=a;at[i-16]=(float(i-16)+h)/7.;out[i-16]=e;best=min(best,a);
            }
                float3 o=0,n=0;
                float sum=0;
                for(int i=0;i<7;i++) {
                    float w=exp((best-near[i])*.16);
                    o+=out[i]*w;n+=(b[i+16].b.xyz-b[i+16].a.xyz)*w;f.along+=at[i]*w;sum+=w;
                }
                f.along/=sum;
                n=normalize(n);
                float3 across=normalize(cross(n,float3(0,0,1))+float3(1e-4,0,0));
                float angle=atan2(dot(o,cross(across,n)),dot(o,across));
                f.wrap=angle;
                // Locks of bristle twist up into the point, then hold a bead of paint.
                float full=smoothstep(.12,.42,f.along)*(1-.55*smoothstep(.7,1.,f.along));
                float fold=1-abs(cos(2.5*angle+4.2*f.along));
                f.tail+=full*.85*fold*fold;
                float wave=cos(5*angle+8.4*f.along);
                // Orange overlaps cream, and the paint sits on top of both.
                float layer=.50+.055*wave;
                f.tail-=.55*saturate((f.along-.2)/.3)*soft(f.along-layer,.012);
                f.tail-=k.mood.w*soft(.735-.05*wave-f.along,.018)*(1-smoothstep(.86,.97,f.along));
            }
            if(dog) {
                // A crimped collar and a rubber, both turned on a lathe.
                float3 end=b[22].b.xyz,axis=normalize(end-b[21].a.xyz),q=p-end;
                float l=dot(q,axis),s=length(q-axis*l),R=b[22].b.w;
                f.along=l;
                float2 c=float2(s-R+1.5,abs(l+2.2)-2.2-R+1.5);
                float rubber=length(max(c,0.))+min(max(c.x,c.y),0.)-1.5;
                float bands=.24*cos(clamp(l+6.9,-1.3,1.3)*4.8);
                c=float2(s-R-.10+bands,abs(l+6.9)-1.9)+.35;
                float collar=length(max(c,0.))+min(max(c.x,c.y),0.)-.35;
                f.tool=min(rubber,collar*.9);
            }
        }

        float3 q=faceSpace(p,b,k);
        // Soft light only needs the big forms, kept just inside the real ones.
        if(coarse) {
            float3 m=float3(q.xy,abs(q.z));
            f.head=dog?min(length(q)-9.3,stroke(q,float4(4,-1.6,0,5.0),float4(20.4,0,0,2.2)))
                      :min(length(q)-8.4,stroke(m,float4(1,-3,4,3.4),float4(-5,-3.4,12.5,.4)));
            f.tongue=f.eye=f.nose=50;f.lid=f.mouth=50;
        } else {
            float away=dog?stroke(q,float4(0,0,0,12.6),float4(20,-1.,0,8.2)):length(q)-16.6;
            f.head=f.tongue=f.eye=f.nose=f.lid=f.mouth=away;
            if(away<1.6)sculptHead(q,k,f);
        }
        float e0=earAt(q,k.ear[0]),e1=earAt(q,k.ear[1]);
        f.ear=min(e0,e1);
        f.side=e1<e0;
        return f;
    }
    float shape(Field f) {
        float d=join(f.trunk,f.tail,dog?3.4:3.0);
        d=join(d,f.head,1.3);
        d=join(d,f.ear,dog?.35:1.3);
        return min(min(d,f.tool),min(f.eye,min(f.tongue,f.nose)));
    }
    float field(float3 p,constant Bone *b,constant Skull &k) {return shape(sampleAt(p,b,k,false));}
    float mass(float3 p,constant Bone *b,constant Skull &k) {return shape(sampleAt(p,b,k,true));}
    """#
}
