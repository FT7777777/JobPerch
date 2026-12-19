/// Run both phases in WebKit's isolated client world. Only the reviewed
/// control itself can receive an answer, even if the page clones its markup.
public enum ReviewedForm {
    public static func script(values: String, plan: String = "null") -> String {
        #"""
        (() => {
          const values = \#(values), plan = \#(plan);
          const groups = {
            name: ['full name'], first_name: ['first name','given name'], last_name: ['last name','family name','surname'], email: ['email'], phone: ['phone','telephone','mobile'],
            city: ['city','address level2'], linkedin: ['linkedin'], portfolio: ['portfolio','personal website','personal site','your website','your site'],
            tell: ['about yourself','tell us about yourself','summary'], why_company: ['why do you want to work here','why company'],
            experience_summary: ['relevant experience','describe your experience'], skills_summary: ['skills','expertise'],
            education: ['education','degree'], years_experience: ['years of experience','years experience'], customer: ['difficult customer'],
            strengths: ['greatest strengths','strengths'], why_remote: ['why remote'], setup: ['home office','work space'],
            availability: ['availability','when can you start'], salary: ['salary expectations','pay expectations'],
            leaving: ['why are you leaving'], cover_letter: ['cover letter','cover note']
          };

          const normalize = s => s.replace(/([a-z])([A-Z])/g,'$1 $2').toLowerCase().replace(/[_\s-]+/g,' ').trim();
          const excluded = /company|employer|organization|equal employment|gender|ethnicity|race|veteran|disability|citizenship|work authorization|social security|ssn|date of birth|birth date|password|salary history|current salary|reference|emergency contact|one time code|verification code|bank account|credit card|passport|signature/;
          const tokens = new Map(Object.entries({'given-name':'first_name','family-name':'last_name',name:'name',email:'email',tel:'phone','address-level2':'city'}));
          function inspect(e) {
            if (!e?.isConnected || e.matches(':disabled') || e.readOnly || e.value || e.multiple ||
                e.closest('[hidden],[inert],[aria-hidden="true" i],[aria-disabled="true" i]')) return;
            if (e.tagName === 'INPUT' && !['text','email','tel','url','number'].includes(e.type)) return;
            if (!e.offsetWidth || !e.offsetHeight || getComputedStyle(e).visibility !== 'visible') return;
            for (let n=e; n; n=n.parentElement) if (getComputedStyle(n).opacity === '0') return;
            const refs = attr => (e.getAttribute(attr)||'').split(/\s+/).map(id=>id && document.getElementById(id)?.textContent).filter(Boolean).join(' ');
            const parts = [refs('aria-labelledby'),e.getAttribute('aria-label'),...Array.from(e.labels || []).map(l=>l.innerText),
              e.placeholder,e.name,e.id,e.autocomplete].filter(Boolean);
            const text = normalize(parts.join(' '));
            const context = [refs('aria-describedby'),e.getAttribute('aria-describedby'),e.closest('fieldset')?.querySelector('legend')?.innerText];
            if (!text || excluded.test(normalize([...parts,...context].join(' '))) ||
                /business|corporate/.test(text) && /site|url|domain/.test(text)) return;
            const key = tokens.get(e.autocomplete?.split(/\s+/).pop()) ||
              Object.keys(groups).find(k=>groups[k].some(term=>(' '+text.replace(/[^\p{L}\p{N}]+/gu,' ')+' ').includes(' '+term+' ')));
            const value = values[key];
            if (!key || !value?.trim() || value.includes('___') || e.maxLength >= 0 && value.length > e.maxLength ||
                e.type==='number' && (key!=='years_experience' || !/^\d+$/.test(value))) return;
            let answer=value, display=value;
            if (e.tagName==='SELECT') {
              const matches=[...e.options].filter(o=>o.value && !o.matches(':disabled') &&
                [o.text,o.value].some(s=>normalize(s)===normalize(value)));
              if (matches.length!==1 || [...e.options].filter(o=>o.value===matches[0].value).length!==1) return;
              answer=matches[0].value;
              display=matches[0].text;
            }
            return {label:parts[0].trim(),value:display,answer,stamp:JSON.stringify([parts,context,key,e.type,answer])};
          }
          if (!plan) {
            const preview=[], pending=globalThis.jobPerchReview=new Map();
            for (const e of document.querySelectorAll('input,textarea,select')) {
              const field=inspect(e);
              if (!field) continue;
              const id=crypto.randomUUID();
              pending.set(id,{e,stamp:field.stamp});
              preview.push({id,label:field.label,value:field.value});
            }
            return preview;
          }
          const pending=globalThis.jobPerchReview;
          delete globalThis.jobPerchReview;
          let filled=0;
          for (const p of plan) {
            const old=pending?.get(p.id);
            if (!old) continue;
            const field=inspect(old.e);
            if (!field || field.stamp!==old.stamp || field.label!==p.label || field.value!==p.value) continue;
            old.e.value=field.answer;
            old.e.dispatchEvent(new Event('input',{bubbles:true}));
            old.e.dispatchEvent(new Event('change',{bubbles:true}));
            if (old.e.value===field.answer) filled++;
          }
          return {filled,skipped:plan.length-filled,total:plan.length};
        })()
        """#
    }
}
