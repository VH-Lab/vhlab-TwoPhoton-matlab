function outfile = tpCompareExperimentDirs(exppathA, exppathB, outfile)
% TPCOMPAREEXPERIMENTDIRS - Compare two copies of a vhlab 2-photon experiment directory
%
% OUTFILE = TPCOMPAREEXPERIMENTDIRS(EXPPATHA, EXPPATHB, [OUTFILE])
%
% Compares two copies of an experiment directory (for example, '2007-03-01'
% and '2007-03-01bkup') and writes a plain-text report to OUTFILE of
%
%   1. Files that are in only one copy, or that differ in size (TIFF files are
%      counted but not listed one by one)
%   2. The cells in the experiment file (analysis/experiment) of each copy:
%      cells in only one copy and, for cells in both, the associates that are
%      in only one copy or that have different data
%   3. The stack files (analysis/scratch/*.stack): differences in the slice
%      list, the cell list, the changes, and the stack associates
%
% Cells are matched by name with any trailing date removed, so
% 'cell_tp_001_005_2007_03_01' matches in both copies.
%
% If OUTFILE is not given, the report is written to
% 'tpCompare_<name of A>_vs_<name of B>.txt' in the current directory.
%
% Neither directory is modified. vhlab-library-matlab should be on the path so
% that the cells (MEASUREDDATA objects) can be read.
%
% Example:
%    tpCompareExperimentDirs('/data/2007-03-01','/data/2007-03-01bkup');

if nargin<3, outfile = ''; end;
exppathA = localStrip(exppathA); exppathB = localStrip(exppathB);
[~,nameA] = fileparts(exppathA); [~,nameB] = fileparts(exppathB);
if isempty(outfile), outfile = fullfile(pwd,['tpCompare_' nameA '_vs_' nameB '.txt']); end;

fid = fopen(outfile,'wt');
if fid<0, error(['Could not open ' outfile ' for writing.']); end;
closer = onCleanup(@() fclose(fid));
P = @(varargin) localPrint(fid,varargin{:});

P('TPCOMPAREEXPERIMENTDIRS report, version 1');
P('A: %s', exppathA);
P('B: %s', exppathB);

% --- 1. Files ---

P(' ');
P('===== 1. FILES =====');
[fa,sa,da] = localListFiles(exppathA);
[fb,sb,db] = localListFiles(exppathB);
istif = @(c) ~cellfun(@isempty,regexpi(c,'\.tiff?$','once'));
P('A: %d files (%d TIFFs); B: %d files (%d TIFFs)', numel(fa), sum(istif(fa)), numel(fb), sum(istif(fb)));
onlyA = setdiff(fa,fb); onlyB = setdiff(fb,fa);
P('TIFFs only in A: %d; TIFFs only in B: %d', sum(istif(onlyA)), sum(istif(onlyB)));
P('TIFFs only in A, by directory: %s', localCounts(cellfun(@fileparts,onlyA(istif(onlyA)),'UniformOutput',false)));
P('TIFFs only in B, by directory: %s', localCounts(cellfun(@fileparts,onlyB(istif(onlyB)),'UniformOutput',false)));
onlyA = onlyA(~istif(onlyA)); onlyB = onlyB(~istif(onlyB));
P('Other files only in A (%d):', numel(onlyA));
for i=1:numel(onlyA), k = find(strcmp(onlyA{i},fa),1); P('   %-70s %10d bytes  %s', onlyA{i}, sa(k), da{k}); end;
P('Other files only in B (%d):', numel(onlyB));
for i=1:numel(onlyB), k = find(strcmp(onlyB{i},fb),1); P('   %-70s %10d bytes  %s', onlyB{i}, sb(k), db{k}); end;
[common,ia,ib] = intersect(fa,fb);
differ = find(sa(ia)~=sb(ib));
tifdiffer = istif(common(differ));
P('Files in both with different sizes: %d (%d of them TIFFs)', numel(differ), sum(tifdiffer));
for i=differ(:)', % TIFFs included: a TIFF that differs in size is worth seeing
	P('   %-70s A: %10d bytes %s | B: %10d bytes %s', common{i}, sa(ia(i)), da{ia(i)}, sb(ib(i)), db{ib(i)});
end;
samesize = find(sa(ia)==sb(ib) & ~istif(common));
datediffer = samesize(~strcmp(da(ia(samesize)),db(ib(samesize))));
P('Non-TIFF files in both with the same size: %d (%d with different modification dates)', numel(samesize), numel(datediffer));
P('Same-size non-TIFF files under 50 MB whose contents differ:');
ndiff = 0;
for i=samesize(:)',
	if sa(ia(i))>50e6, continue; end;
	if ~localSameBytes(fullfile(exppathA,common{i}),fullfile(exppathB,common{i})),
		ndiff = ndiff + 1;
		P('   %-70s A: %s | B: %s', common{i}, da{ia(i)}, db{ib(i)});
	end;
end;
P('   (%d files)', ndiff);

% --- 2. Experiment files ---

P(' ');
P('===== 2. CELLS AND ASSOCIATES (analysis/experiment) =====');
try,
	localCompareExperimentFiles(P, fullfile(exppathA,'analysis','experiment'), fullfile(exppathB,'analysis','experiment'));
catch err,
	P('***ERROR comparing experiment files: %s', err.message);
end;

% --- 3. Stacks ---

P(' ');
P('===== 3. STACK FILES (analysis/scratch) =====');
da_ = dir(fullfile(exppathA,'analysis','scratch','*.stack'));
db_ = dir(fullfile(exppathB,'analysis','scratch','*.stack'));
stacks = union({da_.name},{db_.name});
for i=1:numel(stacks),
	P(' ');
	P('--- %s ---', stacks{i});
	fA = fullfile(exppathA,'analysis','scratch',stacks{i});
	fB = fullfile(exppathB,'analysis','scratch',stacks{i});
	if ~isfile(fA), P('   only in B'); continue; end;
	if ~isfile(fB), P('   only in A'); continue; end;
	try,
		localCompareStacks(P, fA, fB);
	catch err,
		P('   ***ERROR comparing stacks: %s', err.message);
	end;
end;

P(' ');
P('===== END OF REPORT =====');
disp(['Wrote ' outfile]);

end % tpCompareExperimentDirs

% =====================================================================

function localCompareExperimentFiles(P, fA, fB)
if ~isfile(fA), P('No experiment file in A.'); end;
if ~isfile(fB), P('No experiment file in B.'); end;
if ~isfile(fA) || ~isfile(fB), return; end;
dA = dir(fA); dB = dir(fB);
P('A: %d bytes, %s', dA.bytes, dA.date);
P('B: %d bytes, %s', dB.bytes, dB.date);
w = warning('off','all');
zA = load(fA,'-mat'); zB = load(fB,'-mat');
warning(w);
vA = fieldnames(zA); vB = fieldnames(zB);
kA = regexprep(vA,'_\d{4}_\d{2}_\d{2}$',''); kB = regexprep(vB,'_\d{4}_\d{2}_\d{2}$','');
P('A: %d variables; B: %d variables', numel(vA), numel(vB));
[~,i1] = setdiff(kA,kB); [~,i2] = setdiff(kB,kA);
P('Variables only in A (%d): %s', numel(i1), localJoin(vA(i1),' '));
P('Variables only in B (%d): %s', numel(i2), localJoin(vB(i2),' '));
[~,ia,ib] = intersect(kA,kB);

typesOnlyA = {}; typesOnlyB = {}; typesDiffer = {}; typesSame = {};
exampleDiffer = containers.Map();
ncellsdiffer = 0; nidentical = 0; couldread = true;
celldiffs = {};
for c=1:numel(ia),
	a = zA.(vA{ia(c)}); b = zB.(vB{ib(c)});
	if ~strncmp(vA{ia(c)},'cell',4),
		if ~isequaln(a,b), P('Variable %s (not a cell) differs.', vA{ia(c)}); end;
		continue;
	end;
	AA = localAssociates(a); AB = localAssociates(b);
	if isempty(AA) && isempty(AB) && couldread,
		P('Could not read associates of %s (class %s); is vhlab-library-matlab on the path?', vA{ia(c)}, class(a));
		couldread = false;
	end;
	tA = {AA.type}; tB = {AB.type};
	oa = setdiff(tA,tB); ob = setdiff(tB,tA);
	typesOnlyA = [typesOnlyA oa]; typesOnlyB = [typesOnlyB ob]; %#ok<AGROW>
	both = intersect(tA,tB);
	thisdiffer = {};
	for t=1:numel(both),
		x = AA(find(strcmp(both{t},tA),1)).data; y = AB(find(strcmp(both{t},tB),1)).data;
		if isequaln(x,y),
			typesSame{end+1} = both{t}; %#ok<AGROW>
		else,
			typesDiffer{end+1} = both{t}; thisdiffer{end+1} = both{t}; %#ok<AGROW>
			if ~isKey(exampleDiffer,both{t}),
				exampleDiffer(both{t}) = sprintf('%s: A=%s | B=%s', vA{ia(c)}, localDescribe(x), localDescribe(y));
			end;
		end;
	end;
	if isempty(oa) && isempty(ob) && isempty(thisdiffer),
		nidentical = nidentical + 1;
	else,
		ncellsdiffer = ncellsdiffer + 1;
		celldiffs{end+1} = sprintf('%s: %d types only in A, %d only in B, %d differ', vA{ia(c)}, numel(oa), numel(ob), numel(thisdiffer)); %#ok<AGROW>
	end;
end;
P(' ');
P('Cells in both: %d with identical associates, %d with differences', nidentical, ncellsdiffer);
P(' ');
P('Associate types present only in A (number of cells): %s', localCounts(typesOnlyA));
P(' ');
P('Associate types present only in B (number of cells): %s', localCounts(typesOnlyB));
P(' ');
P('Associate types in both whose data differ (number of cells): %s', localCounts(typesDiffer));
P(' ');
P('Associate types in both whose data are the same (number of cells): %s', localCounts(typesSame));
P(' ');
P('One example of each differing type:');
k = keys(exampleDiffer);
for i=1:numel(k), P('   %-45s %s', k{i}, exampleDiffer(k{i})); end;
P(' ');
P('Cells with differences:');
for i=1:numel(celldiffs), P('   %s', celldiffs{i}); end;
end

function localCompareStacks(P, fA, fB)
dA = dir(fA); dB = dir(fB);
P('   A: %d bytes, %s; B: %d bytes, %s', dA.bytes, dA.date, dB.bytes, dB.date);
A = load(fA,'-mat'); B = load(fB,'-mat');
fn = union(fieldnames(A),fieldnames(B));
for i=1:numel(fn),
	if ~isfield(A,fn{i}), P('   variable %s only in B', fn{i}); continue; end;
	if ~isfield(B,fn{i}), P('   variable %s only in A', fn{i}); continue; end;
	if isequaln(A.(fn{i}),B.(fn{i})), same = 'IDENTICAL'; else, same = 'DIFFERENT'; end;
	P('   %-12s %s (A: %s; B: %s)', fn{i}, same, localDescribe(A.(fn{i})), localDescribe(B.(fn{i})));
end;
if isfield(A,'slicelist') && isfield(B,'slicelist'),
	P('   slice directories A: %s', localJoin({A.slicelist.dirname},' '));
	P('   slice directories B: %s', localJoin({B.slicelist.dirname},' '));
end;
if isfield(A,'celllist') && isfield(B,'celllist') && ~isempty(A.celllist) && ~isempty(B.celllist),
	nA = arrayfun(@(c) sprintf('cell %d ref %s',c.index,c.dirname), A.celllist, 'UniformOutput', false);
	nB = arrayfun(@(c) sprintf('cell %d ref %s',c.index,c.dirname), B.celllist, 'UniformOutput', false);
	P('   cells only in A (%d): %s', numel(setdiff(nA,nB)), localJoin(setdiff(nA,nB),'; '));
	P('   cells only in B (%d): %s', numel(setdiff(nB,nA)), localJoin(setdiff(nB,nA),'; '));
	[common,ia,ib] = intersect(nA,nB);
	moved = {}; relabeled = {};
	for i=1:numel(common),
		a = A.celllist(ia(i)); b = B.celllist(ib(i));
		if ~isequaln(a.pixelinds,b.pixelinds) || ~isequaln(a.xi,b.xi) || ~isequaln(a.yi,b.yi), moved{end+1} = common{i}; end; %#ok<AGROW>
		if ~isequaln(a.type,b.type) || ~isequaln(a.labels,b.labels), relabeled{end+1} = common{i}; end; %#ok<AGROW>
	end;
	P('   cells in both: %d; with a different outline: %d; with a different type or labels: %d', numel(common), numel(moved), numel(relabeled));
	if ~isempty(relabeled), P('      relabeled: %s', localJoin(relabeled,'; ')); end;
	if isfield(A,'changes') && isfield(B,'changes'),
		nchanged = 0;
		for i=1:numel(common),
			ca = []; cb = [];
			if numel(A.changes)>=ia(i), ca = A.changes{ia(i)}; end;
			if numel(B.changes)>=ib(i), cb = B.changes{ib(i)}; end;
			if ~isequaln(ca,cb), nchanged = nchanged + 1; end;
		end;
		P('   cells in both whose per-recording changes differ: %d', nchanged);
	end;
end;
end

% =====================================================================

function A = localAssociates(md)
A = struct('type',{},'owner',{},'data',{},'desc',{});
try,
	A = findassociate(md,'','','');
	return;
catch,
end;
try,
	w = warning('off','all');
	s = struct(md);
	warning(w);
	if isfield(s,'associates'), A = s.associates; end;
catch,
end;
end

function [names,sizes,dates] = localListFiles(root)
% all files under ROOT, as paths relative to ROOT
names = {}; sizes = []; dates = {};
todo = {''};
while ~isempty(todo),
	rel = todo{1}; todo(1) = [];
	d = dir(fullfile(root,rel));
	for i=1:numel(d),
		nm = d(i).name;
		if isempty(nm) || nm(1)=='.' || strcmpi(nm,'Thumbs.db'), continue; end;
		if d(i).isdir,
			todo{end+1} = fullfile(rel,nm); %#ok<AGROW>
		else,
			names{end+1,1} = fullfile(rel,nm); sizes(end+1,1) = d(i).bytes; dates{end+1,1} = d(i).date; %#ok<AGROW>
		end;
	end;
end;
end

function b = localSameBytes(f1,f2)
b = false;
fid1 = fopen(f1,'r'); fid2 = fopen(f2,'r');
if fid1>0 && fid2>0,
	b = isequal(fread(fid1,Inf,'*uint8'),fread(fid2,Inf,'*uint8'));
end;
if fid1>0, fclose(fid1); end;
if fid2>0, fclose(fid2); end;
end

function p = localStrip(p)
p = char(p);
while numel(p)>1 && any(p(end)=='/\'), p = p(1:end-1); end;
if ~isfolder(p), error(['No such directory: ' p]); end;
end

function localPrint(fid, varargin)
if numel(varargin)==1, str = varargin{1}; else, str = sprintf(varargin{:}); end;
fprintf(fid,'%s\n',str);
disp(str);
end

function s = localCounts(c)
if isempty(c), s = '(none)'; return; end;
[u,~,j] = unique(c);
n = accumarray(j(:),1);
parts = cell(1,numel(u));
for i=1:numel(u), parts{i} = sprintf('%s(%d)',u{i},n(i)); end;
s = localJoin(parts,' ; ');
end

function s = localDescribe(v)
sz = strrep(regexprep(mat2str(size(v)),'[\[\]]',''),' ','x');
s = sprintf('%s %s', class(v), sz);
try,
	if ischar(v),
		if numel(v)<=120, s = [s ' ''' v(:)' '''']; end;
	elseif (isnumeric(v) || islogical(v)) && numel(v)<=12 && ~isempty(v),
		s = [s ' ' mat2str(double(v),6)];
	elseif iscellstr(v) && numel(v)<=10 && ~isempty(v),
		s = [s ' {' localJoin(v,', ') '}'];
	elseif isstruct(v),
		s = [s ' fields: ' localJoin(fieldnames(v),',')];
	end;
catch,
end;
end

function s = localJoin(c, delim)
if isempty(c), s = ''; return; end;
s = strjoin(reshape(c,1,[]), delim);
end
