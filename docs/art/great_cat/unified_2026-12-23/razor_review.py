import sys
source=open('../../dot/head_profile_review.py',encoding='utf8').read().split('with ProcessPoolExecutor')[0]
source=source.replace('from identity_materials import make_thick_model','from polish_run import thick_model as make_thick_model').replace("HEAD={'head'","HEAD={'eye_glint','head'").replace("'eye','lid'","'eye_glint','eye','lid'")
exec(source)
for j in jobs:
 if j[0].startswith(('original','razorface')) and j[3].endswith(sys.argv[1]):
    T.render(j)

