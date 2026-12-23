shader_type spatial;
render_mode unshaded, cull_disabled;
#include "res://shaders/calm.gdshaderinc"
uniform vec3 field_pos = vec3(0.,-100.,0.);
uniform vec4 charge : source_color;
uniform float clock = 0.;
uniform int city_type = 0;
// Мир отвечает на игрока: волна от смены полюса, комбо и притяжение шара. alive = 0 — «Меньше движения».
uniform float flip_age = 9.;
uniform float combo = 0.;
uniform float alive = 1.;
uniform float rise = 100000.;   // появление мира: до какого места дороги дома уже выросли
uniform vec3 wake_y = vec3(-1000.);   // у каких мест дороги проснулись механизмы (WakeLights)
uniform vec3 wake_k = vec3(0.);
uniform vec3 wake_up = vec3(0.);           // насколько поднялись их маяки (mode 9)
uniform bool backdrop = true;   // false — арки ворот на трассе: они остаются яркими
varying vec3 pos;
varying float lamp;
varying float windows;
varying float plane;
varying float ripple;
varying float beacon;                      // 0 — дома, 1 — корпус маяка, 2 — его лампа

void vertex(){
	float mode=UV2.x;
	float t=clock;
	float phase=MODEL_MATRIX[3].y+UV.y;
	lamp=UV2.y;
	windows=0.;
	vec3 near_mech=MODEL_MATRIX[3].y+UV.yyy-wake_y;
	float turn=dot(wake_k,exp(-near_mech*near_mech*0.03));
	if(mode==1. || mode==7.){
		float a=t*(mode==1.?1.:-1.)*(city_type==4?2.3:0.54)+turn*2.6*alive;
		mat2 m=mat2(vec2(cos(a),sin(a)),vec2(-sin(a),cos(a)));
		VERTEX.xy=UV+m*(VERTEX.xy-UV);
		NORMAL.xy=m*NORMAL.xy;
	}else if(mode==2.){
		VERTEX.z+=0.34*sin(phase+t*1.72);
		VERTEX.y+=0.13*cos(t+phase);
	}else if(mode==3.){
		lamp*=0.73+0.27*sin(5.*t+phase);
		if(city_type==2){VERTEX.z+=0.12*sin(phase+t*4.);}
	}else if(mode==4.){
		VERTEX.y+=mod(t*4.5*sign(VERTEX.x)+phase*0.34,14.)-7.;
	}else if(mode==5.){
		VERTEX.z+=0.55*sin(phase+t*3.1);
	}else if(mode==6.){
		float k=fract(floor((VERTEX.z+0.02)*4.)*0.2+t*0.72+MODEL_MATRIX[3].y*0.21);
		VERTEX.xy=UV+(VERTEX.xy-UV)*max(0.001,sin(k*3.14159));
		VERTEX.z=0.1+k*1.95;
		VERTEX.x+=0.23*sin(k*5.);
	}else if(mode==8.){windows=1.;}
	vec3 slot=step(abs(MODEL_MATRIX[3].yyy-wake_y),vec3(0.05));
	beacon=mode==9.?1.+step(0.5,lamp):0.;
	if(mode==9.){VERTEX.z-=(1.-dot(slot,wake_up))*1.5;}
	if(rise<90000. && backdrop){   // у каждого мира дома появляются по-своему
		float wy=MODEL_MATRIX[3].y+VERTEX.y;
		float g=clamp((rise-wy)/7.,0.,1.);
		float sx=sign(VERTEX.x);
		if(city_type==0){VERTEX.z=min(VERTEX.z,mix(-6.,5.,g));}                              // город строится по этажам
		else if(city_type==1){VERTEX.x+=sx*7.*(1.-g)*(1.-g);VERTEX.z-=2.*(1.-g);}            // кристаллы приплывают с боков
		else if(city_type==2){VERTEX.z=mix(-7.,VERTEX.z,g*(1.+0.55*sin(g*3.14159)*(1.-g)*2.));} // выпрыгивают, как в книжке-раскладушке
		else if(city_type==3){float s=g*5.;VERTEX.z=mix(-6.,VERTEX.z,(floor(s)+smoothstep(0.4,1.,fract(s)))/5.);} // поднимаются ступенями
		else{float o=step(1.,mod(floor(wy/4.),2.));VERTEX.x+=sx*9.*(1.-smoothstep(o*0.4,0.6+o*0.4,g));}          // секции цеха въезжают по очереди
	}
	pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	plane=abs(NORMAL.y);
	float power=max(0.,1.-abs(field_pos.y-pos.y)*0.42);
	float side=smoothstep(-2.,2.,field_pos.x*sign(pos.x));
	float wave=power*side;
	if(city_type==2 && mode==3.){VERTEX.z+=wave*0.43;}
	float away=abs(field_pos.y-pos.y);
	float front=away-flip_age*20.;
	ripple=backdrop?exp(-front*front*0.12)*exp(-flip_age*1.5)*alive:0.;
	if(backdrop && mode>0.5){
		if(city_type==1 && (mode==2.||mode==5.)){      // кристаллы отклоняются от шара
			VERTEX.x+=sign(pos.x)*(power*0.42+ripple*0.3)*alive;
		}else if(city_type==2 && (mode==3.||mode==5.)){ // панели комикса подпрыгивают с комбо и кренятся к шару
			VERTEX.z+=combo*alive*0.30*abs(sin(t*6.+phase));
			VERTEX.x-=sign(pos.x)*wave*alive*0.12*VERTEX.z;
		}else if(city_type==4 && mode==6.){             // стружка тянется к стене, у которой шар
			VERTEX.x-=sign(pos.x)*wave*alive*0.4;
		}
	}
	float diffuse=max(0.,dot(NORMAL,normalize(vec3(-0.38,-0.55,0.77))));
	float k=city_type==2 ? 0.46+step(0.5,diffuse)*0.35 : 0.29+0.64*diffuse;
	float gleam=0.5+0.5*sin(pos.x*3.3+pos.y*1.6+t*0.7);
	if(city_type==3 || city_type==4){k+=0.4*pow(gleam,6.)*diffuse;}
	vec3 mech=pos.yyy-wake_y;
	float awake=backdrop?dot(wake_k,exp(-mech*mech*0.05)):0.;
	if(beacon>1.5){   // лампа: луч ходит по кругу, рядом с шаром она притухает
		float a=atan(VERTEX.y-UV.y,VERTEX.x-UV.x)-t*5.*alive;
		float near_ball=smoothstep(5.,1.5,abs(field_pos.y-pos.y));
		COLOR.rgb*=mix(0.12,(0.62+0.38*pow(0.5+0.5*cos(a),3.))*(1.-0.6*near_ball),dot(slot,wake_k));
	}else if(beacon>0.5){COLOR.rgb*=0.34+0.6*diffuse;}
	else COLOR.rgb=COLOR.rgb*(k+awake*0.35+lamp*(0.67+awake*0.5))+charge.rgb*(wave*(0.08+lamp*0.25)+ripple*(0.10+lamp*0.35));
}
void fragment(){
	vec3 col=COLOR.rgb;
	if(beacon>0.5){ALBEDO=col;}
	else{
	if(windows>0.5){
		vec2 grid=vec2((plane>0.5?pos.x:pos.y)*4.5,pos.z*3.8);
		vec2 cell=fract(grid);
		float lit=step(0.37,fract(dot(floor(grid),vec2(0.618,0.37))+0.13*sin(clock)));
		col+=vec3(0.12,0.39,0.78)*lit*step(0.3,cell.x)*step(0.5,cell.y);
		col+=charge.rgb*ripple*0.9*step(0.3,cell.x)*step(0.5,cell.y);   // окна загораются цветом полюса
	}
	col*=mix(0.38,0.81,smoothstep(-5.,1.,pos.z));
	ALBEDO=backdrop?calm(col,city_type,1.0):col;
	}
}
