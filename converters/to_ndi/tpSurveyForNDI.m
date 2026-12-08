function outfile = tpSurveyForNDI(exppath, outfile)
% TPSURVEYFORNDI - Write a text report describing a vhlab 2-photon experiment directory
%
% OUTFILE = TPSURVEYFORNDI(EXPPATH, [OUTFILE])
%
% Examines the experiment directory EXPPATH (for example,
% '/data/bddir/2006-11-30') and writes a plain-text report to OUTFILE that
% describes everything an importer to NDI needs to know:
%
%   1. The files in the root directory (and the contents of small text files)
%   2. Each test directory (tNNNNN): its files, reference.txt, filetime.txt,
%      its PrairieView acquisition directories (tNNNNN-001, number of TIFFs),
%      and its stimulus script (stims.mat)
%   3. The experiment file(s) in 'analysis': the cells and their associates
%   4. Each analyzetpstack '.stack' file: slices, cells, changes, associates
%   5. The saved response and raw-data files for each stack and test directory,
%      in the old location (analysis/scratch) and the new one (the test directory)
%
% If EXPPATH has no test directories but has subdirectories that do, then each
% subdirectory is surveyed in turn (one report per experiment).
%
% If OUTFILE is not given, the report is written to
% 'tpSurvey_<experiment name>.txt' in the current directory.
%
% Nothing in EXPPATH is modified.
%
% The vhlab tools (vhlab-toolbox-matlab, vhlab-library-matlab, NewStim) should be
% on the path so that the experiment file and stimulus scripts can be decoded;
% if they are not, the report says what could not be read and carries on.
%
% Example:
%    tpSurveyForNDI('/Users/me/data/bddir/2006-11-30');
%    tpSurveyForNDI('/Users/me/data/bddir'); % all experiments in bddir

if nargin<2, outfile = ''; end;

exppath = char(exppath);
while numel(exppath)>1 && any(exppath(end)=='/\'), exppath = exppath(1:end-1); end;
if ~isfolder(exppath), error(['No such directory: ' exppath]); end;

[testdirs,otherdirs] = localTestDirs(exppath);

if isempty(testdirs), % maybe this is a directory of experiments
	outfile = {};
	for i=1:numel(otherdirs),
		sub = fullfile(exppath,otherdirs{i});
		if ~isempty(localTestDirs(sub)),
			outfile{end+1} = tpSurveyForNDI(sub); %#ok<AGROW>
		end;
	end;
	if isempty(outfile),
		error(['Found no test directories (directories with reference.txt) in ' exppath ' or its subdirectories.']);
	end;
	return;
end;

[~,expname] = fileparts(exppath);
if isempty(outfile), outfile = fullfile(pwd,['tpSurvey_' expname '.txt']); end;

fid = fopen(outfile,'wt');
if fid<0, error(['Could not open ' outfile ' for writing.']); end;
closer = onCleanup(@() fclose(fid));

P = @(varargin) localPrint(fid,varargin{:});

P('TPSURVEYFORNDI report, version 2');
P('Experiment: %s', expname);
P('Path: %s', exppath);
P('MATLAB: %s', version);
needed = {'dirstruct','measureddata','findassociate','periodicstim','stimscript','sswhatvaries','analyzetpstack'};
for i=1:numel(needed),
	P('  on path? %-16s %d', needed{i}, ~isempty(which(needed{i})));
end;

% --- 1. Root directory ---

P(' ');
P('===== 1. ROOT DIRECTORY =====');
d = localDir(exppath);
files = d(~[d.isdir]);
P('Subdirectories (%d): %s', sum([d.isdir]), localJoin({d([d.isdir]).name},' '));
P('Files (%d):', numel(files));
for i=1:numel(files),
	P('  %-40s %10d bytes  %s', files(i).name, files(i).bytes, files(i).date);
	[~,~,ext] = fileparts(files(i).name);
	if strcmpi(ext,'.txt') && files(i).bytes<2000,
		P('    contents: %s', localOneLine(fullfile(exppath,files(i).name)));
	end;
end;

% --- 2. Test directories ---

P(' ');
P('===== 2. TEST DIRECTORIES =====');
alldirnames = {d([d.isdir]).name};
for t=1:numel(testdirs),
	try,
		localSurveyTestDir(P, exppath, testdirs{t}, alldirnames);
	catch err,
		P('  ***ERROR surveying %s: %s', testdirs{t}, err.message);
	end;
end;
orphans = {};
for i=1:numel(alldirnames),
	tok = regexp(alldirnames{i},'^(.*)-\d+$','tokens','once');
	if ~isempty(tok) && ~ismember(tok{1},testdirs), orphans{end+1} = alldirnames{i}; end; %#ok<AGROW>
end;
P(' ');
P('Acquisition directories with no matching test directory: %s', localJoin(orphans,' '));

% --- 3. Experiment files ---

P(' ');
P('===== 3. ANALYSIS DIRECTORY AND EXPERIMENT FILES =====');
adir = fullfile(exppath,'analysis');
if ~isfolder(adir),
	P('No analysis directory.');
else,
	d = localDir(adir);
	names = {d.name};
	isfig = ~cellfun(@isempty, regexpi(names,'\.(fig|jpg|jpeg|png|tif|tiff|eps|pdf|ai)$','once'));
	P('Figures/images (%d): %s', sum(isfig), localJoin(names(isfig),' '));
	P('Other entries:');
	for i=find(~isfig),
		if d(i).isdir, kind = 'DIR'; else, kind = sprintf('%d bytes',d(i).bytes); end;
		P('  %-40s %-16s %s', d(i).name, kind, d(i).date);
	end;
	for i=find(~isfig & ~[d.isdir]),
		if isempty(regexpi(d(i).name,'^experiment','once')), continue; end;
		try,
			localSurveyExperimentFile(P, fullfile(adir,d(i).name), strcmp(d(i).name,'experiment'));
		catch err,
			P('  ***ERROR surveying %s: %s', d(i).name, err.message);
		end;
	end;
end;

% --- 4 and 5. Stacks and their saved files ---

P(' ');
P('===== 4. STACK FILES =====');
if isfolder(adir),
	d = localDir(adir);
	scratchdirs = {d([d.isdir]).name};
	for s=1:numel(scratchdirs),
		sdir = fullfile(adir,scratchdirs{s});
		st = dir(fullfile(sdir,'*.stack'));
		if isempty(st), continue; end;
		P(' ');
		P('--- Directory analysis/%s: %d stack file(s) ---', scratchdirs{s}, numel(st));
		sd = localDir(sdir);
		P('  All entries: %s', localJoin({sd.name},' '));
		for i=1:numel(st),
			try,
				localSurveyStack(P, exppath, sdir, st(i).name, testdirs);
			catch err,
				P('  ***ERROR surveying %s: %s', st(i).name, err.message);
			end;
		end;
	end;
end;

P(' ');
P('===== END OF REPORT =====');
disp(['Wrote ' outfile]);

end % tpSurveyForNDI

% =====================================================================

function localSurveyTestDir(P, exppath, tdir, alldirnames)
P(' ');
P('--- Test directory %s ---', tdir);
full = fullfile(exppath,tdir);
d = localDir(full);
P('  files: %s', localJoin(arrayfun(@(x) sprintf('%s(%d)',x.name,x.bytes), d(~[d.isdir]),'UniformOutput',false),' '));
if any([d.isdir]), P('  subdirectories: %s', localJoin({d([d.isdir]).name},' ')); end;
small = {'reference.txt','filetime.txt','testdirinfo.txt'};
for i=1:numel(small),
	if isfile(fullfile(full,small{i})),
		P('  %s: %s', small{i}, localOneLine(fullfile(full,small{i})));
	end;
end;
counted = {'twophotontimes.txt','frametrigger.txt','stimtimes.txt','spiketimes.txt','verticalblanking.txt','spike2datalog.txt'};
for i=1:numel(counted),
	fn = fullfile(full,counted{i});
	if isfile(fn),
		txt = fileread(fn);
		lines = regexp(txt,'\r\n|\n|\r','split');
		lines = lines(~cellfun(@isempty,lines));
		first = '';
		if ~isempty(lines), first = lines{1}; end;
		if numel(first)>150, first = [first(1:150) ' ...']; end;
		P('  %s: %d lines; first: %s', counted{i}, numel(lines), first);
		if numel(lines)>1,
			last = lines{end};
			if numel(last)>150, last = [last(1:150) ' ...']; end;
			P('  %s  last: %s', repmat(' ',1,numel(counted{i})), last);
		end;
	end;
end;

 % acquisition directories
pat = ['^' regexptranslate('escape',tdir) '-\d+$'];
acq = alldirnames(~cellfun(@isempty,regexp(alldirnames,pat,'once')));
if isempty(acq), P('  NO acquisition directory (%s-001)', tdir); end;
for a=1:numel(acq),
	ad = localDir(fullfile(exppath,acq{a}));
	nm = {ad(~[ad.isdir]).name};
	istif = ~cellfun(@isempty,regexpi(nm,'\.tiff?$','once'));
	tifs = sort(nm(istif));
	P('  acquisition %s: %d TIFFs; other files: %s', acq{a}, numel(tifs), localJoin(nm(~istif),' | '));
	if any([ad.isdir]), P('    subdirectories: %s', localJoin({ad([ad.isdir]).name},' ')); end;
	if ~isempty(tifs),
		P('    first TIFF: %s   last TIFF: %s', tifs{1}, tifs{end});
		tok = regexp(tifs,'_Ch(\d+)_','tokens','once');
		tok = tok(~cellfun(@isempty,tok));
		if ~isempty(tok), P('    channels in TIFF names: %s', localJoin(unique(cellfun(@(x) x{1},tok,'UniformOutput',false)),' ')); end;
		try,
			info = imfinfo(fullfile(exppath,acq{a},tifs{1}));
			P('    first TIFF: %d x %d, %d bits', info(1).Width, info(1).Height, info(1).BitDepth);
		catch err,
			P('    could not read TIFF info: %s', err.message);
		end;
	end;
	dc = fullfile(exppath,acq{a},'driftcorrect');
	if isfile(dc),
		try,
			z = load(dc,'-mat');
			P('    driftcorrect: %s', localDescribeStruct(z));
		catch err,
			P('    driftcorrect could not be loaded: %s', err.message);
		end;
	end;
end;

 % stimuli
sfile = fullfile(full,'stims.mat');
if ~isfile(sfile),
	P('  NO stims.mat');
	return;
end;
try,
	w = warning('off','all');
	z = load(sfile);
	warning(w);
	P('  stims.mat variables: %s', localDescribeStruct(z));
	if isfield(z,'start'), P('  stims.mat start: %s', localDescribe(z.start)); end;
	if isfield(z,'saveScript'),
		s = z.saveScript;
		P('  saveScript class: %s', class(s));
		try,
			n = numStims(s);
			P('  number of stimuli: %d', n);
			classes = cell(1,n);
			for i=1:n, classes{i} = class(get(s,i)); end;
			P('  stimulus classes: %s', localJoin(unique(classes),' '));
			try,
				do = getDisplayOrder(s);
				P('  display order: %d presentations (%g repeats)', numel(do), numel(do)/n);
			catch,
			end;
			try,
				v = sswhatvaries(s);
				P('  what varies: %s', localJoin(v,', '));
				for k=1:numel(v),
					vals = {};
					for i=1:n,
						p = getparameters(get(s,i));
						if isfield(p,v{k}), vals{end+1} = mat2str(p.(v{k})); else, vals{end+1} = 'n/a'; end; %#ok<AGROW>
					end;
					P('    %s: %s', v{k}, localJoin(vals,' '));
				end;
			catch err,
				P('  sswhatvaries failed: %s', err.message);
			end;
			p = getparameters(get(s,1));
			P('  parameters of stimulus 1: %s', localDescribeStruct(p));
			p = getparameters(get(s,n));
			P('  parameters of stimulus %d (last): %s', n, localDescribeStruct(p));
		catch err,
			P('  could not decode saveScript (is NewStim on the path?): %s', err.message);
		end;
	end;
	if isfield(z,'MTI2'),
		P('  MTI2: %d entries', numel(z.MTI2));
		try,
			P('  MTI2{1}: %s', localDescribeStruct(z.MTI2{1}));
		catch,
		end;
	end;
catch err,
	P('  ***could not load stims.mat: %s', err.message);
end;
end % localSurveyTestDir

% =====================================================================

function localSurveyExperimentFile(P, fn, detailed)
P(' ');
[~,nm,ext] = fileparts(fn);
P('--- Experiment file analysis/%s%s ---', nm, ext);
w = warning('off','all');
z = load(fn,'-mat');
warning(w);
vars = fieldnames(z)';
classes = cellfun(@(v) class(z.(v)), vars, 'UniformOutput', false);
P('  %d variables; classes: %s', numel(vars), localCounts(classes));
prefix = regexprep(vars,'_\d.*$','');
P('  variable name prefixes: %s', localCounts(prefix));
if ~isempty(vars),
	P('  first names: %s', localJoin(vars(1:min(6,numel(vars))),' '));
end;
iscellvar = strncmp(vars,'cell',4);
 % group the cells by the reference number in the name (cell_tp_REF_INDEX_DATE)
tok = regexp(vars(iscellvar),'^(.*?_\d+)_\d+_','tokens','once');
tok = tok(~cellfun(@isempty,tok));
if ~isempty(tok), P('  cells by name/reference: %s', localCounts(cellfun(@(x) x{1},tok,'UniformOutput',false))); end;
if ~detailed,
	P('  (associates are listed only for the file named ''experiment'')');
	return;
end;

cellvars = vars(iscellvar);
types = {}; nwith = []; examples = {}; uniquevals = {};
for c=1:numel(cellvars),
	A = localAssociates(z.(cellvars{c}));
	if isempty(A) && c==1,
		P('  could not read associates of %s (class %s); is vhlab-library-matlab on the path?', ...
			cellvars{c}, class(z.(cellvars{c})));
	end;
	for a=1:numel(A),
		k = find(strcmp(A(a).type,types),1);
		if isempty(k),
			types{end+1} = A(a).type; nwith(end+1) = 0; %#ok<AGROW>
			examples{end+1} = localDescribe(A(a).data); uniquevals{end+1} = {}; %#ok<AGROW>
			k = numel(types);
		end;
		nwith(k) = nwith(k) + 1; %#ok<AGROW>
		s = localShortValue(A(a).data);
		if ~isempty(s) && numel(uniquevals{k})<12 && ~ismember(s,uniquevals{k}),
			uniquevals{k}{end+1} = s;
		end;
	end;
end;
P('  %d cells; %d distinct associate types', numel(cellvars), numel(types));
P(' ');
P('  Associates whose type contains ''test'' (these label the test directories):');
for k=1:numel(types),
	if ~isempty(regexpi(types{k},'test','once')),
		P('    [%4d cells] %-45s values: %s', nwith(k), types{k}, localJoin(uniquevals{k},' ; '));
	end;
end;
P(' ');
P('  All associate types:');
[~,order] = sort(lower(types));
for k=order,
	if isempty(uniquevals{k}),
		P('    [%4d cells] %-45s %s', nwith(k), types{k}, examples{k});
	else,
		P('    [%4d cells] %-45s %s | values: %s', nwith(k), types{k}, examples{k}, localJoin(uniquevals{k},' ; '));
	end;
end;
if ~isempty(cellvars),
	P(' ');
	P('  Full associate list of the first cell, %s:', cellvars{1});
	A = localAssociates(z.(cellvars{1}));
	for a=1:numel(A),
		P('    %-45s owner=%-20s %s', A(a).type, localChar(A(a).owner), localDescribe(A(a).data));
	end;
end;
end % localSurveyExperimentFile

% =====================================================================

function localSurveyStack(P, exppath, sdir, stackfile, testdirs)
P(' ');
[~,stackname] = fileparts(stackfile);
P('  --- Stack %s ---', stackfile);
w = warning('off','all');
st = load(fullfile(sdir,stackfile),'-mat');
warning(w);
P('    variables: %s', localDescribeStruct(st));
slicedirs = {};
if isfield(st,'slicelist'),
	P('    slicelist fields: %s', localJoin(fieldnames(st.slicelist),' '));
	for i=1:numel(st.slicelist),
		P('      slice %d: %s', i, localDescribeStruct(st.slicelist(i)));
	end;
	slicedirs = {st.slicelist.dirname};
end;
if isfield(st,'celllist') && ~isempty(st.celllist),
	cl = st.celllist;
	P('    celllist: %d entries; fields: %s', numel(cl), localJoin(fieldnames(cl),' '));
	P('      by dirname (where first drawn): %s', localCounts({cl.dirname}));
	P('      by type: %s', localCounts({cl.type}));
	labels = {};
	for i=1:numel(cl),
		L = cl(i).labels;
		if ischar(L), L = {L}; end;
		if iscell(L), labels = [labels L(:)']; end; %#ok<AGROW>
	end;
	labels = labels(cellfun(@ischar,labels));
	P('      labels: %s', localCounts(labels));
	P('      index range: %d to %d', min([cl.index]), max([cl.index]));
	P('      first cell: %s', localDescribeStruct(cl(1)));
else,
	P('    celllist is missing or empty');
end;
if isfield(st,'changes'),
	ch = st.changes;
	nonempty = 0; total = 0; dirs = {}; notpresent = {};
	for i=1:numel(ch),
		if ~isempty(ch{i}),
			nonempty = nonempty + 1; total = total + numel(ch{i});
			dirs = [dirs {ch{i}.dirname}]; %#ok<AGROW>
			for j=1:numel(ch{i}),
				if ~ch{i}(j).present, notpresent{end+1} = ch{i}(j).dirname; end; %#ok<AGROW>
			end;
			if nonempty==1, P('    first non-empty change (cell %d): %s', i, localDescribeStruct(ch{i}(1))); end;
		end;
	end;
	P('    changes: %d entries; %d cells have changes; %d changes in all', numel(ch), nonempty, total);
	P('      changes by dirname: %s', localCounts(dirs));
	P('      present==0 by dirname: %s', localCounts(notpresent));
end;
if isfield(st,'assoclist'),
	A = st.assoclist;
	P('    assoclist: %d entries', numel(A));
	for a=1:numel(A),
		try,
			P('      %-40s %s', A(a).type, localDescribe(A(a).data));
		catch,
		end;
	end;
end;

P(' ');
P('    ===== 5. SAVED FILES FOR STACK %s =====', stackname);
checkdirs = unique([slicedirs(:)' testdirs(:)']);
for t=1:numel(checkdirs),
	td = checkdirs{t};
	candidates = { ...
		fullfile(sdir,[stackname '_' td]), 'responses, old location'; ...
		fullfile(exppath,td,[stackname '_' td '.mat']), 'responses, new location'; ...
		fullfile(sdir,[stackname '_' td '_raw']), 'raw, old location'; ...
		fullfile(exppath,td,[stackname '_' td '_raw.mat']), 'raw, new location'};
	found = false;
	for c=1:size(candidates,1),
		fn = candidates{c,1};
		if ~isfile(fn), continue; end;
		found = true;
		dd = dir(fn);
		P('    %s [%s]: %d bytes, %s', td, candidates{c,2}, dd.bytes, dd.date);
		try,
			w = warning('off','all');
			g = load(fn,'-mat');
			warning(w);
			P('      variables: %s', localDescribeStruct(g));
			if isfield(g,'listofcellnames') && ~isempty(g.listofcellnames),
				n = g.listofcellnames;
				refs = regexp(n,'ref (.*)$','tokens','once');
				refs = refs(~cellfun(@isempty,refs));
				P('      %d cell names; first: ''%s''; by ref dir: %s', numel(n), n{1}, ...
					localCounts(cellfun(@(x) x{1},refs,'UniformOutput',false)));
			end;
			if isfield(g,'resps') && ~isempty(g.resps),
				P('      resps(1): %s', localDescribeStruct(g.resps(1)));
				try,
					P('      resps(1).curve(1,:) (stimulus values): %s', mat2str(g.resps(1).curve(1,:),4));
					P('      trials per stimulus in resps(1).ind: %s', mat2str(cellfun(@numel,g.resps(1).ind)));
				catch,
				end;
			end;
			if isfield(g,'data') && iscell(g.data) && ~isempty(g.data),
				P('      data: %s cell; data{1}: %s', mat2str(size(g.data)), localDescribe(g.data{1}));
			end;
			if isfield(g,'t') && iscell(g.t) && ~isempty(g.t),
				tt = g.t{1};
				P('      t{1}: %s', localDescribe(tt));
				if isnumeric(tt) && numel(tt)>2,
					tt = tt(:);
					P('      t{1} runs from %.4f to %.4f, median step %.5f', tt(1), tt(end), median(diff(tt)));
				end;
			end;
		catch err,
			P('      ***could not load: %s', err.message);
		end;
	end;
	if ~found && ismember(td,slicedirs),
		P('    %s: in the slice list but NO saved response or raw files', td);
	end;
end;

P(' ');
P('    ===== 6. DO THE STACK''S CELLS AND CHANGES AGREE WITH THE SAVED FILES? (%s) =====', stackname);
try,
	nonemptybeyond = 0;
	if isfield(st,'changes'),
		for i=(numel(st.celllist)+1):numel(st.changes),
			if ~isempty(st.changes{i}), nonemptybeyond = nonemptybeyond + 1; end;
		end;
	end;
	P('    non-empty change entries beyond the end of the cell list: %d', nonemptybeyond);
	cells = tpStackCellInfo(fullfile(sdir,stackfile), exppath);
	shifts = [];
	for i=1:numel(cells),
		for r=1:numel(cells(i).recordings),
			shifts(end+1) = sqrt((cells(i).recordings(r).x-mean(st.celllist(i).xi(:)))^2 + ...
				(cells(i).recordings(r).y-mean(st.celllist(i).yi(:)))^2); %#ok<AGROW>
		end;
	end;
	if ~isempty(shifts),
		P('    distance (pixels) between a cell''s outline in a recording and where it was drawn: median %.1f, 95th percentile %.1f, max %.1f', ...
			median(shifts), prctile(shifts,95), max(shifts));
	end;
	for t=1:numel(slicedirs),
		td = slicedirs{t};
		expected = {}; notpresent = 0;
		for i=1:numel(cells),
			r = find(strcmp({cells(i).recordings.dirname},td),1);
			if isempty(r), continue; end;
			if cells(i).recordings(r).present, expected{end+1} = cells(i).name; else, notpresent = notpresent + 1; end; %#ok<AGROW>
		end;
		[respfile,rawfile] = tpStackSavedFilenames(fullfile(sdir,stackfile), td, exppath);
		line = sprintf('    %s: stack says %d cells present, %d marked not present', td, numel(expected), notpresent);
		files = {respfile,rawfile}; kinds = {'responses','raw'};
		for k=1:2,
			if isempty(files{k}), line = [line sprintf('; %s file: none', kinds{k})]; continue; end; %#ok<AGROW>
			g = load(files{k},'-mat','listofcellnames');
			line = [line sprintf('; %s file: %d cells (%d not expected, %d expected but missing)', kinds{k}, ...
				numel(g.listofcellnames), numel(setdiff(g.listofcellnames,expected)), numel(setdiff(expected,g.listofcellnames)))]; %#ok<AGROW>
		end;
		P(line);
	end;
catch err,
	P('    ***ERROR in section 6: %s', err.message);
end;
end % localSurveyStack

% =====================================================================

function A = localAssociates(md)
% return the associates of a measureddata object as a struct array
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

function [testdirs,otherdirs] = localTestDirs(p)
d = localDir(p);
d = d([d.isdir]);
istest = false(1,numel(d));
for i=1:numel(d),
	istest(i) = isfile(fullfile(p,d(i).name,'reference.txt'));
end;
testdirs = sort({d(istest).name});
otherdirs = sort({d(~istest).name});
end

function d = localDir(p)
% directory listing without hidden entries
d = dir(p);
keep = true(1,numel(d));
for i=1:numel(d),
	keep(i) = ~isempty(d(i).name) && d(i).name(1)~='.' && ~strcmpi(d(i).name,'Thumbs.db');
end;
d = d(keep);
d = d(:)';
end

function localPrint(fid, varargin)
if numel(varargin)==1,
	str = varargin{1};
else,
	str = sprintf(varargin{:});
end;
fprintf(fid,'%s\n',str);
disp(str);
end

function s = localOneLine(fn)
% the contents of a small text file on one line
try,
	s = fileread(fn);
	s = regexprep(strtrim(s),'\r\n|\n|\r',' // ');
	s = regexprep(s,'\t',' <tab> ');
	if numel(s)>600, s = [s(1:600) ' ...']; end;
catch err,
	s = ['(could not read: ' err.message ')'];
end;
end

function s = localCounts(c)
% 'a(3) b(1)' for a cell array of strings
if isempty(c), s = '(none)'; return; end;
c = c(cellfun(@ischar,c));
[u,~,j] = unique(c);
n = accumarray(j(:),1);
parts = cell(1,numel(u));
for i=1:numel(u), parts{i} = sprintf('%s(%d)',u{i},n(i)); end;
if numel(parts)>40, parts = [parts(1:40) {sprintf('... and %d more',numel(parts)-40)}]; end;
s = localJoin(parts,' ');
end

function s = localChar(v)
if ischar(v), s = v; else, s = ['<' class(v) '>']; end;
end

function s = localShortValue(v)
% a short string for a value that is worth listing, or '' if it is not short
s = '';
if ischar(v),
	if numel(v)<=80, s = ['''' v(:)' '''']; end;
elseif iscellstr(v),
	if numel(v)<=8, s = ['{' localJoin(v(:)',',') '}']; end;
elseif (isnumeric(v) || islogical(v)) && numel(v)==1,
	% scalars differ for every cell; not useful as a list of unique values
end;
end

function s = localDescribe(v)
% class, size and (if short) the value of a variable
sz = regexprep(mat2str(size(v)),'[\[\]]','');
sz = strrep(sz,' ','x');
s = sprintf('%s %s', class(v), sz);
try,
	if ischar(v),
		if numel(v)<=120, s = [s ' ''' v(:)' '''']; end;
	elseif (isnumeric(v) || islogical(v)) && numel(v)<=12 && ~isempty(v),
		s = [s ' ' mat2str(double(v),5)];
	elseif iscellstr(v) && numel(v)<=10 && ~isempty(v),
		s = [s ' {' localJoin(v(:)',', ') '}'];
	elseif isstruct(v) && numel(v)==1,
		s = [s ' fields: ' localJoin(fieldnames(v)',',')];
	elseif isstruct(v),
		s = [s ' fields: ' localJoin(fieldnames(v)',',')];
	end;
catch,
end;
end

function s = localDescribeStruct(z)
% describe each field of a structure (or the variables of a loaded file)
if ~isstruct(z), s = localDescribe(z); return; end;
if numel(z)~=1, s = localDescribe(z); return; end;
fn = fieldnames(z);
parts = cell(1,numel(fn));
for i=1:numel(fn),
	parts{i} = [fn{i} '=<' localDescribe(z.(fn{i})) '>'];
end;
s = localJoin(parts,'; ');
end

function s = localJoin(c, delim)
% STRJOIN for a cell array of any shape
if isempty(c), s = ''; return; end;
s = strjoin(reshape(c,1,[]), delim);
end
