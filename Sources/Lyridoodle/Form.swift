/// Signed distances for the articulated characters, in Dock points.
extension Painter {
  static let form = #"""
    #include <metal_stdlib>
    using namespace metal;
    struct Bone { float4 a,b; };
    struct Ear { float4 root,axis,face,bend; };
    // Everything about the head arrives in skull space, ready to use.
    struct Skull {
        float4 forward,up,side;
        float4 mood;   // jaw, nap, joy, eraser pressure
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
    // A shallow oval inlaid on the curved forehead. The eye follows the
    // temple as the head turns, with the outer corner just above the inner.
    float2 orbit(float3 q,constant Skull &k) {
        float3 m=float3(q.xy,abs(q.z));
        float u=dot(m.xz-(dog?float2(9.85,6.66):float2(8.84,6.64)),float2(-.465,.886));
        float v=q.y-(dog?.84:.22)+(dog?-.03:-.11)*u;
        return float2(u,v);
    }
    float aperture(constant Skull &k) {
        return saturate((k.lids.x-k.lids.y)/(dog?2.8:2.72));
    }
    float eyeAt(float2 uv,constant Skull &k) {
        float a=aperture(k);
        float x=uv.x/(dog?3.18:2.98);
        float arc=(.58-1.28*k.mood.y)*(1.-x*x);
        float y=uv.y-(1.-a)*(arc-.5);
        float height=mix(.60,dog?3.84:3.38,a);
        return (length(float2(x,y/height))-1.)*min(height,3.);
    }

    // The mouth belongs to the end of the muzzle. Stop the cut at the
    // front of the jaw so the smile never runs across the cheek.
    float2 mouthUV(float3 q,constant Skull &k) {
        float open=saturate(k.mood.x);
        float x=q.z/(dog?3.06:2.64);
        float y=q.y+(dog?5.08:4.08);
        y-=mix(1.08,.44,open)*x*x+(dog?.02:.49)*exp(-10.*x*x);
        return float2(x,y);
    }
    float mouthAt(float3 q,constant Skull &k) {
        float2 uv=mouthUV(q,k);
        float t=saturate(k.mood.x);
        float r=mix(.36,dog?2.20:1.70,t);
        float x=uv.x*(1.+t*.12*max(0.,-uv.y));
        float d=(length(float2(x,(uv.y+r-.48)/r))-1.)*r;
        d=max(d,(abs(uv.x)-1.)*2.75);
        return max(d,(dog?11.6:9.5)-q.x);
    }
    struct Field {
        float trunk,leg,paw,tail,tool,head,eye,ear,nose,mouth;
        float along,sock;
        int side;
    };
    void sculptHead(float3 q,constant Skull &k,thread Field &f) {
        float3 m=float3(q.xy,abs(q.z));
        float jaw=saturate(k.mood.x);
        float d;
        if(dog) {
            d=egg(q-float3(-1.15,.75,0),float3(12.3,11.66,13.36));
            d=join(d,egg(q-float3(1.15,-2.6,0),float3(9.5,6.7,13.45)),3.35);
            d=join(d,egg(q-float3(12.6,-2.4,0),float3(5.75,3.87,4.78)),2.55);
            d=join(d,egg(q-float3(11.,-4.95-1.75*jaw,0),float3(5.82,3.1,5.0)),2.25);
            float3 button=q-float3(17.9,0,0);
            button.z*=1.+.26*smoothstep(.25,3.55,-q.y);
            button.x+=.12*max(0.,-q.y);
            f.nose=(length(button)-3.5)*.87;
        } else {
            d=egg(q-float3(-.95,.45,0),float3(11.1,10.05,12.8));
            d=join(d,egg(q-float3(1.1,-2.45,0),float3(9.25,6.75,13.1)),2.45);
            float3 v=m;
            float tuft=max(0.,v.z-10.);
            v.y-=.066*tuft*tuft;
            d=join(d,stroke(v,float4(.6,-3.25,8.8,4.96),float4(-2.1,-3.5,15.8,.87)),1.7);
            d=join(d,egg(q-float3(9.5,-1.8,0),float3(5.14,3.55,4.75)),2.35);
            d=join(d,egg(q-float3(8.1,-3.98-1.05*jaw,0),float3(5.03,3.05,5.7)),2.1);
            float3 button=q-float3(14.,0,0);
            button.z*=1.+.4*smoothstep(.08,2.4,-q.y);
            f.nose=(length(button)-2.3)*.82;
        }
        f.mouth=mouthAt(q,k);
        f.head=carve(d,max(f.mouth,-.32-1.65*jaw-d),.18);
        float2 uv=orbit(q,k);
        float outwards=dot(m.xz-(dog?float2(9.85,6.66):float2(8.84,6.64)),float2(.886,.465));
        float lens=outwards-1.10+.044*dot(uv,uv);
        float cap=max(lens,d-.52);
        f.eye=-join(-eyeAt(uv,k),-cap,.44);
        f.eye=max(f.eye,-1.35-outwards);
    }

    float earAt(float3 q,constant Ear &e) {
        float L=e.root.w;
        float3 v=q-e.root.xyz;
        float l=dot(v,e.axis.xyz),s=saturate(l/L);
        v-=e.bend.xyz*s*s;
        float across=dot(v,cross(e.axis.xyz,e.face.xyz)),deep=dot(v,e.face.xyz);
        if(dog) {
            // Plump, pendulous ears with a broad end and a narrow hinge.
            float wide=.62+.62*s;
            float3 uvw=float3(l-.45*L,across/wide,deep+.016*across*across);
            return egg(uvw,float3(L*.579,7.45,3.65))*.77;
        }
        // A rounded triangle with a shallow hollow on its forward face.
        float3 c=float3(l,across,deep+.033*across*across);
        float outer=stroke(c*float3(1,1,1.55),float4(0,0,0,6.88),float4(L-1.3,0,0,1.65))*.64;
        float cup=stroke(c*float3(1,1,1.4),float4(2.,0,5.3,4.64),float4(L-3.0,0,2.3,.95))*.71;
        return carve(outer,cup,.65);
    }

    Field sampleAt(float3 p,constant Bone *b,constant Skull &k) {
        Field f;
        // One continuous back through hips, middle and chest.
        float3 A=b[12].a.xyz,C=b[13].b.xyz,M=2*b[12].b.xyz-.5*(A+C);
        float t=saturate((p.x-A.x)/(C.x-A.x)),u=1-t;
        float3 v=p-(A*u*u+M*2*u*t+C*t*t);
        float r=b[12].a.w*u*(1-2*t)+b[12].b.w*4*t*u+b[13].b.w*t*(2*t-1);
        float around=length(v.yz*float2(1,1.04));
        float d=(length(float2(around,v.x))-r)*.96;
        d=join(d,rod(p,b[14]),dog?4.2:3.4);
        f.leg=50;f.paw=50;f.sock=50;
        if(p.y<24) {
            for(int i=0;i<12;i+=3) {
                // A ray along the body must not step over a leg or the tail.
                float away=abs(p.x-b[i].a.x)-19.;
                if(away>8.){f.leg=min(f.leg,away);continue;}
                float3 w=p-b[i+2].a.xyz,toe=b[i+2].b.xyz-b[i+2].a.xyz;
                float2 dir=normalize(toe.xy);
                w=float3(dot(w.xy,dir),dot(w.xy,float2(-dir.y,dir.x)),w.z);
                float foot=egg(float3(w.x-1.05,w.y+.40,w.z),dog?float3(4.65,3.35,3.9):float3(4.05,2.99,3.45));
                foot=max(foot,-w.y-b[i+2].a.w);
                float leg=join(rod(p,b[i]),rod(p,b[i+1]),1.6);
                leg=join(leg,foot,2.35);
                if(leg<f.leg) f.sock=w.y-(dog?1.68:4.65)+.07*(w.x*w.x+w.z*w.z)-.16*w.x;
                f.leg=min(f.leg,leg);
                f.paw=min(f.paw,foot);
            }
        }
        f.trunk=join(d,f.leg,dog?2.7:2.9);

        f.tail=p.x-b[16].a.x-7.;
        f.tool=50;f.along=0;
        if(f.tail<11. || (!dog && k.mood.y>0)) {
            f.tail=40;
            for(int i=16;i<(dog?22:23);i++) {
                f.tail=join(f.tail,rod(p,b[i]),dog?.95:(i==22?.52:1.65));
            }
            if(dog) {
                float3 end=b[22].b.xyz,axis=normalize(end-b[21].a.xyz),q=p-end;
                // Square the tip against the baseline as the rubber presses down.
                axis=normalize(mix(axis,float3(0,1,0),k.mood.w));
                float l=dot(q,axis),s=length(q-axis*l),R=b[22].b.w;
                f.along=l;
                float2 c=float2(s-R+1.8,abs(l+1.9)-1.9-R+1.8);
                float rubber=length(max(c,0.))+min(max(c.x,c.y),0.)-1.8;
                c=float2(s-R-.28,abs(l+6.75)-1.65)+.65;
                float collar=length(max(c,0.))+min(max(c.x,c.y),0.)-.65;
                f.tool=min(rubber,collar);
            }
        }

        float3 q=faceSpace(p,b,k);
        float away=length(q)-(dog?21.45:17.4);
        f.head=f.eye=f.nose=f.mouth=away;
        if(away<1.8)sculptHead(q,k,f);
        float e0=earAt(q,k.ear[0]),e1=earAt(q,k.ear[1]);
        f.ear=min(e0,e1);
        f.side=e1<e0;
        return f;
    }
    float shadeField(float3 p,constant Bone *b,constant Skull &k) {
        float d=rod(p,b[12]);
        d=min(d,rod(p,b[13]));
        d=min(d,rod(p,b[14]));
        float3 q=faceSpace(p,b,k);
        d=min(d,length(q)-(dog?11.55:10.65));
        d=min(d,stroke(q,float4(4,-1,0,5.8),float4(dog?17.9:14.,-.9,0,dog?3.3:2.5)));
        for(int j=0;j<12;j+=3) {
           d=min(d,rod(p,b[j]));
           d=min(d,rod(p,b[j+1]));
        }
        for(int j=17;j<23;j+=2)d=min(d,rod(p,b[j]));
        return min(d,min(earAt(q,k.ear[0]),earAt(q,k.ear[1])));
    }
    float shape(Field f) {
        float d=join(f.trunk,f.tail,dog?3.4:3.0);
        d=join(d,f.head,.93);
        d=join(d,f.ear,dog?.32:1.55);
        return min(min(d,f.tool),min(f.eye,f.nose));
    }
    float field(float3 p,constant Bone *b,constant Skull &k) {return shape(sampleAt(p,b,k));}
    """#
}
