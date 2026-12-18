"""Named historical presets. Configurations are read from the original boards."""
from .generator import Spec
PRESETS = {
 'ruby_duelist': Spec(head='shield',antenna='spiral',jaw='classic',scythe='scimitar',material='ruby',eyes='emerald',blade='steel',hilt='brass'),
 'sapphire_regent': Spec(head='crowned',antenna='feather',jaw='hooked',scythe='sword',material='sapphire',eyes='amber',blade='blade_gold',hilt='brass_regent'),
 'sapphire_regent_ruby': Spec(head='crowned',antenna='feather',jaw='hooked',scythe='sword',material='sapphire',eyes='spiral',blade='blade_ruby',hilt='brass_regent'),
 'viper_chimera': Spec(head='viper',scythe='sword',material='sapphire',eyes='serpent',blade='blade_ruby',hilt='brass_regent'),   # experimental cross-species head
}
BOARD = {'ruby_duelist':'mantis_ruby_duelist.png','sapphire_regent':'mantis_sapphire_regent.png','sapphire_regent_ruby':'mantis_sapphire_regent_ruby_balanced.png','viper_chimera':'mantis_viper_chimera.png'}
