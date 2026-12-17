exec(open('eye3.py').read())
OUT='/home/claude/work/out/'
def col(items,path,title):
    L=[]
    for n,txt,key,box,s,mk in items:
        z=pair(key,'',box,s,0,False);d=ImageDraw.Draw(z);W=(z.size[0]-10)//2
        for (x,y,w,h) in mk:
            a,_,c,_=box
            for o in(0,W+10):d.rectangle((o+(x-c)*s-3,26+(y-a)*s-3,o+(x-c+w)*s+2,26+(y-a+h)*s+2),outline=(255,90,160),width=3)
        d.text((2,4),'ORIGINAL',font=font(15),fill=(180,192,193));d.text((W+12,4),'RESTORED',font=font(15),fill=(180,192,193));L.append((n,txt,z))
    w=1000;h=64+sum(z.size[1]+72 for *_,z in L);Z=Image.new('RGB',(w,h),(31,38,41));d=ImageDraw.Draw(Z);d.text((16,14),title,font=font(26,True),fill=(242,240,223));y=62
    for n,t,z in L:
        d.text((16,y),n,font=font(21,True),fill=(242,240,223));d.text((16,y+27),t,font=font(16),fill=(180,192,193));Z.paste(z,((w-z.size[0])//2,y+50));y+=z.size[1]+72
    Z.save(path);print(path,Z.size)
S=(55,140,80,172)
col([('1. Frost on chitin','Mine is solid bands with stray blue icicles. Yours is patchy, two-toned and reaches the legs.',('study','Chitin + Frost',90),S,5,[]),
('2. Flames','Mine are taller and paler, and add a second flame on the near arm.',('study','Chitin + Fire',90),S,5,[(148,57,13,20),(149,83,10,15)]),
('3. Hot patches in stone','Yours has solid glowing patches at the hip and arm. Mine only has thin seams.',('study','Stone + Fire',90),S,5,[(111,108,12,12),(145,83,12,18)]),
('4. Ice patch at the hip','Same thing in frost: the solid ice patch is missing.',('study','Stone + Frost',90),S,5,[(111,108,12,12),(145,83,12,18)])],OUT+'Noticeable_1_fire_and_frost.png','NOTICEABLE: FIRE AND FROST')
col([('5. Sword handles','Yours has a separate pommel and a dark grip. Mine is one solid gold bar.',('preset','sapphire_regent',0),(88,118,86,154),7,[(91,96,12,12),(137,96,12,12)]),
('6. Arrowhead from behind','Your head overlaps the eyes. Mine shows the whole eye.',('head','arrowhead',180),(56,82,92,148),8,[]),
('7. Scimitar side','Your lower blade is bright. Mine has a grey stripe down it.',('preset','ruby_duelist',90),(72,122,130,170),9,[]),
('8. Viper face','My eye is bigger and the chin line is too bright.',('preset','viper_chimera',90),(60,96,124,172),9,[]),
('9. Thorn scythe side','Fewer and shorter thorns, and no light inner edge.',('scythe','thorn',90),(84,124,142,180),10,[]),
('10. Saw scythe side','The light inner edge of the teeth is missing.',('scythe','saw',90),(84,124,142,180),10,[]),
('11. Feather antennae from behind','Same outline, but the light and dark pattern differs.',('preset','sapphire_regent',180),(28,66,88,152),7,[]),
('12. Broadjaw','The mouth corners are softer.',('head','broadjaw',0),(74,108,94,146),8,[])],OUT+'Noticeable_2_shapes.png','NOTICEABLE: PARTS AND CREATURES')
